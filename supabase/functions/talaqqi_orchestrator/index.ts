import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'npm:@supabase/supabase-js@2.45.6'
import { AccessToken, RoomServiceClient } from 'npm:livekit-server-sdk'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

// ============================================================================
// HELPER: Buat RoomServiceClient dari URL LiveKit (WebSocket → HTTPS)
// ============================================================================
function createRoomServiceClient(livekitUrl: string, apiKey: string, apiSecret: string): RoomServiceClient {
  // LiveKit RoomServiceClient butuh HTTP URL, bukan WSS
  const httpUrl = livekitUrl.replace(/^wss?:\/\//, 'https://');
  return new RoomServiceClient(httpUrl, apiKey, apiSecret);
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { action, orgId, guruName, santriName, classType, halaqohTitle, roomName: reqRoomName, deviceId } = await req.json()

    if (!orgId) throw new Error('orgId wajib diisi');

    // Wasl: Privacy-first auth – tidak menggunakan Supabase Auth user JWT.
    // Keamanan dijamin oleh --no-verify-jwt saat deploy + validasi orgId di DB.
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? ''
    );

    // ==========================================
    // VALIDASI OTORITAS USTADZ (Perangkat Wajib Terdaftar Resmi)
    // ==========================================
    if (['start_class', 'end_class', 'mute_all', 'unmute_all'].includes(action)) {
      if (!deviceId) {
        throw new Error('Device ID wajib disertakan untuk menjalankan aksi ustadz.');
      }

      // Periksa apakah perangkat ustadz ini terdaftar dan aktif untuk organisasi ini
      const { data: deviceRecord } = await supabaseClient
        .from('teacher_devices')
        .select('id, is_active')
        .eq('org_id', orgId)
        .eq('device_id', deviceId)
        .eq('is_active', true)
        .maybeSingle();

      if (!deviceRecord) {
        return new Response(
          JSON.stringify({ error: 'Akses ditolak: Perangkat Anda belum terdaftar sebagai ustadz berlisensi untuk lembaga ini.' }),
          { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 403 }
        );
      }
    }


    // ==========================================
    // 0. AMBIL SERVER LIVEKIT DINAMIS DARI DATABASE
    // ==========================================
    const { data: serverData, error: serverError } = await supabaseClient.rpc(
      'get_organization_servers_rpc',
      { p_org_id: orgId }
    );

    if (serverError) {
      throw new Error(`RPC Error: ${serverError.message}`);
    }

    if (!serverData || !serverData.success) {
      throw new Error(`Data server tidak ditemukan untuk Org ID: ${orgId}`);
    }

    if (!serverData.primary_server) {
      throw new Error(`Organisasi ini belum di-assign ke Server LiveKit (Primary Server NULL). Silakan cek Dashboard Admin.`);
    }

    const livekitUrl: string = serverData.primary_server.livekit_url;
    const livekitApiKey: string = serverData.primary_server.livekit_api_key;
    const livekitApiSecret: string = serverData.primary_server.livekit_api_secret;

    if (!livekitUrl || !livekitApiKey || !livekitApiSecret) {
      throw new Error('Gagal mendapatkan kredensial Server LiveKit. Pastikan konfigurasi server sudah lengkap di Dashboard Admin.');
    }

    // ==========================================
    // 1. ALUR GURU: MEMBUKA KELAS
    // ==========================================
    if (action === 'start_class') {
      if (!guruName) throw new Error('guruName wajib diisi');

      let roomName = '';
      let sessionData: any = null;

      let existingQuery = supabaseClient
        .from('talaqqi_sessions')
        .select('*')
        .eq('org_id', orgId)
        .eq('is_live', true);

      if (classType) {
        existingQuery = existingQuery.eq('class_type', classType);
      }

      const { data: existingSession } = await existingQuery
        .limit(1)
        .maybeSingle();

      if (existingSession && existingSession.is_live && existingSession.room_name && !existingSession.room_name.endsWith('_closed')) {
        roomName = existingSession.room_name;
        // Ustadz kembali ke sesi yang sedang berjalan / keluar sementara:
        // Update hanya field esensial guru tanpa menimpa spotlighted_student_id, mushaf, dll.
        const { data: updatedSession, error: updateError } = await supabaseClient
          .from('talaqqi_sessions')
          .update({
            teacher_name: guruName,
            is_live: true,
            is_temporary_away: false,
            updated_at: new Date().toISOString()
          })
          .eq('org_id', orgId)
          .eq('room_name', roomName)
          .select()
          .single();

        if (updateError) {
          console.error('[start_class] Error update existing session:', updateError);
          sessionData = existingSession;
        } else {
          sessionData = updatedSession;
        }
      } else {
        const sessionId = crypto.randomUUID().replace(/-/g, '').substring(0, 8);
        const prefix = classType === 'private' ? 'private' : 'halaqoh';
        roomName = `${prefix}_${orgId}_${sessionId}`;

        const { data: newSession, error: sessionError } = await supabaseClient
          .from('talaqqi_sessions')
          .upsert({
            org_id: orgId,
            teacher_name: guruName,
            room_name: roomName,
            is_live: true,
            is_temporary_away: false,
            class_type: classType || 'halaqoh',
            halaqoh_title: halaqohTitle || (classType === 'private' ? 'Kelas Private' : 'Kelas Halaqoh'),
            updated_at: new Date().toISOString()
          })
          .select()
          .single();
        
        if (sessionError) throw sessionError;
        sessionData = newSession;
      }

      const identity = `guru_${guruName.toLowerCase().replace(/[^a-z0-9]/g, '_')}`;
      const at = new AccessToken(livekitApiKey, livekitApiSecret, {
        identity: identity,
        name: guruName,
      });

      at.addGrant({
        roomJoin: true,
        room: roomName,
        canPublish: true,
        canPublishData: true,
        canSubscribe: true,
        roomAdmin: true,
      });

      const token = await at.toJwt();

      return new Response(
        JSON.stringify({ 
          token, 
          roomName, 
          livekitUrl, // Kembalikan URL spesifik dari DB agar Flutter tidak perlu mencari lagi
          session: sessionData,
          message: 'Kelas berhasil dibuka!'
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      )
    } 
    
    // ==========================================
    // 2. ALUR MURID: MASUK KELAS
    // ==========================================
    else if (action === 'join_class') {
      if (!santriName) throw new Error('santriName wajib diisi');

      // Periksa masa aktif lisensi lembaga
      const { data: orgData } = await supabaseClient
        .from('organizations')
        .select('is_active, expired_at')
        .eq('id', orgId)
        .maybeSingle();

      if (orgData) {
        if (!orgData.is_active || (orgData.expired_at && new Date(orgData.expired_at) < new Date())) {
          return new Response(
            JSON.stringify({ error: 'Masa aktif lisensi lembaga ini telah berakhir. Silakan hubungi admin.' }),
            { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 403 }
          );
        }
      }

      let query = supabaseClient
        .from('talaqqi_sessions')
        .select('room_name, is_live, class_type')
        .eq('org_id', orgId)
        .eq('is_live', true);

      if (classType) {
        query = query.eq('class_type', classType);
      }

      const { data: sessionData, error: sessionError } = await query
        .limit(1)
        .maybeSingle();
        
      if (sessionError || !sessionData || !sessionData.is_live || !sessionData.room_name || sessionData.room_name.endsWith('_closed')) {
        return new Response(
          JSON.stringify({ error: 'Ustadz belum membuka kelas. Silakan tunggu.' }),
          { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
        )
      }

      const roomName = sessionData.room_name;
      const effectiveClassType = (sessionData.class_type || classType || 'halaqoh').toLowerCase();
      const cleanName = santriName.toLowerCase().replace(/[^a-z0-9]/g, '_');
      const safeSuffix = deviceId ? deviceId.slice(-4) : Math.random().toString(36).substring(2, 6);
      const identity = `santri_${cleanName}_${safeSuffix}`;

      // ─────────────────────────────────────────────────────────────
      // Server-Side 1-on-1 Gating untuk Kelas Private:
      // Mencegah dua santri masuk ke room yang sama secara bersamaan (anti race-condition & deep-link bypass)
      // ─────────────────────────────────────────────────────────────
      if (effectiveClassType === 'private') {
        try {
          const roomSvc = createRoomServiceClient(livekitUrl, livekitApiKey, livekitApiSecret);
          const participants = await roomSvc.listParticipants(roomName);
          const otherSantri = (participants || []).find(
            (p) => p.identity && p.identity.startsWith('santri_') && p.identity !== identity
          );
          if (otherSantri) {
            const occName = otherSantri.name || 'santri lain';
            return new Response(
              JSON.stringify({
                error: `Sesi privat sedang berlangsung dengan ${occName}. Mohon menunggu giliran Anda.`,
                isOccupied: true,
                occupiedBy: occName,
              }),
              { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 409 }
            );
          }
        } catch (occErr) {
          console.warn('[join_class] Warning saat cek okupansi private room (room mungkin baru/belum ada):', occErr);
        }
      }

      const at = new AccessToken(livekitApiKey, livekitApiSecret, {
        identity: identity,
        name: santriName,
      });

      at.addGrant({
        roomJoin: true,
        room: roomName,
        canPublish: true,
        canPublishData: true,
        canSubscribe: true,
        roomAdmin: false,
      });

      const token = await at.toJwt();

      return new Response(
        JSON.stringify({ 
          token, 
          roomName,
          livekitUrl, // Sama, berikan URL server-nya ke murid
          message: 'Berhasil bergabung ke kelas'
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      )
    }

    // ==========================================
    // 3. ALUR GURU: MENGAKHIRI KELAS (AUTO-CLEANUP)
    // Menghapus Room dari server LiveKit secara paksa sehingga semua santri
    // langsung ter-disconnect via RoomDisconnectedEvent tanpa perlu menunggu
    // heartbeat timeout. DB juga diperbarui menjadi is_live: false.
    // ==========================================
    else if (action === 'end_class') {
      if (!reqRoomName) throw new Error('roomName wajib diisi untuk end_class');

      // Validasi kepemilikan room: Cegah ustadz mengakhiri room lembaga lain
      if (!reqRoomName.includes(orgId)) {
        const { data: sessionRecord } = await supabaseClient
          .from('talaqqi_sessions')
          .select('room_name')
          .eq('org_id', orgId)
          .eq('room_name', reqRoomName)
          .maybeSingle();

        if (!sessionRecord) {
          return new Response(
            JSON.stringify({ error: 'Akses ditolak: Room ini tidak terdaftar untuk lembaga Anda.' }),
            { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 403 }
          );
        }
      }

      const roomSvc = createRoomServiceClient(livekitUrl, livekitApiKey, livekitApiSecret);

      // Hapus room dari server LiveKit (kick semua participant otomatis)
      try {
        await roomSvc.deleteRoom(reqRoomName);
        console.log(`[end_class] Room "${reqRoomName}" berhasil dihapus dari server LiveKit.`);
      } catch (e) {
        // Room mungkin sudah tidak ada (sudah timeout sendiri) — tetap lanjutkan cleanup DB
        console.warn(`[end_class] deleteRoom warning (mungkin room sudah tidak ada): ${e}`);
      }

      // Update status di database menjadi tidak aktif
      const closedRoomName = reqRoomName.endsWith('_closed') ? reqRoomName : `${reqRoomName}_closed`;
      await supabaseClient
        .from('talaqqi_sessions')
        .update({
          is_live: false,
          room_name: closedRoomName,
          updated_at: new Date().toISOString(),
        })
        .eq('org_id', orgId)
        .eq('room_name', reqRoomName);

      return new Response(
        JSON.stringify({ message: 'Kelas berhasil diakhiri. Room dihapus dari server.' }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      )
    }

    // ==========================================
    // 4. ALUR GURU: BISUKAN SEMUA SANTRI (TOGGLE MUTE ALL)
    // Mematikan / mengaktifkan kembali mic semua participant santri di level
    // server LiveKit. Santri TIDAK bisa mengabaikan perintah ini karena
    // enforcement dilakukan di SFU, bukan hanya di client Flutter.
    // ==========================================
    else if (action === 'mute_all' || action === 'unmute_all') {
      if (!reqRoomName) throw new Error('roomName wajib diisi untuk mute_all/unmute_all');

      // Validasi kepemilikan room: Cegah muting pada room milik lembaga lain
      if (!reqRoomName.includes(orgId)) {
        const { data: sessionRecord } = await supabaseClient
          .from('talaqqi_sessions')
          .select('room_name')
          .eq('org_id', orgId)
          .eq('room_name', reqRoomName)
          .maybeSingle();

        if (!sessionRecord) {
          return new Response(
            JSON.stringify({ error: 'Akses ditolak: Room ini tidak terdaftar untuk lembaga Anda.' }),
            { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 403 }
          );
        }
      }

      const shouldMute = action === 'mute_all';
      const roomSvc = createRoomServiceClient(livekitUrl, livekitApiKey, livekitApiSecret);

      // Ambil daftar semua participant di room
      let participants: any[] = [];
      try {
        const roomParticipants = await roomSvc.listParticipants(reqRoomName);
        participants = Array.isArray(roomParticipants) ? roomParticipants : [];
      } catch (e) {
        throw new Error(`Gagal mengambil daftar participant: ${e}`);
      }

      // Filter hanya peserta selain guru
      const santriParticipants = participants.filter(
        (p) => p.identity && !p.identity.startsWith('guru_')
      );

      if (santriParticipants.length === 0) {
        return new Response(
          JSON.stringify({ message: 'Tidak ada santri di kelas saat ini.', mutedCount: 0 }),
          { headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
        )
      }

      // Proses mute/unmute semua santri secara paralel
      const muteResults = await Promise.allSettled(
        santriParticipants.flatMap((participant) => {
          const audioTracks = (participant.tracks ?? []).filter(
            (t: any) =>
              t.type === 0 ||
              t.type === 'AUDIO' ||
              t.kind === 'audio' ||
              (typeof t.type === 'string' && t.type.toUpperCase() === 'AUDIO')
          );
          return audioTracks.map((track: any) =>
            roomSvc.mutePublishedTrack(reqRoomName, participant.identity, track.sid, shouldMute)
          );
        })
      );

      const successCount = muteResults.filter((r) => r.status === 'fulfilled').length;
      const failCount = muteResults.filter((r) => r.status === 'rejected').length;

      console.log(
        `[${action}] Room "${reqRoomName}" — ${successCount} track berhasil, ${failCount} gagal. ` +
        `Santri diproses: ${santriParticipants.length}`
      );

      return new Response(
        JSON.stringify({
          message: shouldMute
            ? `${santriParticipants.length} santri berhasil dibisukan.`
            : `${santriParticipants.length} santri diizinkan bicara kembali.`,
          mutedCount: santriParticipants.length,
          successCount,
          failCount,
        }),
        { headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      )
    }

    throw new Error('Action tidak valid.');

  } catch (error) {
    return new Response(
      JSON.stringify({ error: error.message }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
    )
  }
})
