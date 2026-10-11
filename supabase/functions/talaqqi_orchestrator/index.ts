import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'npm:@supabase/supabase-js@2.45.6'
import { AccessToken } from 'npm:livekit-server-sdk'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const { action, orgId, guruName, santriName, classType, halaqohTitle } = await req.json()

    if (!orgId) throw new Error('orgId wajib diisi');

    // Wasl: Privacy-first auth – tidak menggunakan Supabase Auth user JWT.
    // Keamanan dijamin oleh --no-verify-jwt saat deploy + validasi orgId di DB.
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? ''
    );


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

    let livekitUrl = serverData.primary_server.livekit_url;
    let livekitApiKey = serverData.primary_server.livekit_api_key;
    let livekitApiSecret = serverData.primary_server.livekit_api_secret;

    if (!livekitUrl || !livekitApiKey || !livekitApiSecret) {
      throw new Error(`Gagal mendapatkan kredensial Server LiveKit. Data DB: ${JSON.stringify(serverData)}`);
    }

    // ==========================================
    // 1. ALUR GURU: MEMBUKA KELAS
    // ==========================================
    if (action === 'start_class') {
      if (!guruName) throw new Error('guruName wajib diisi');

      let roomName = '';

      let existingQuery = supabaseClient
        .from('talaqqi_sessions')
        .select('room_name, is_live')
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
      } else {
        const sessionId = crypto.randomUUID().replace(/-/g, '').substring(0, 8);
        const prefix = classType === 'private' ? 'private' : 'halaqoh';
        roomName = `${prefix}_${orgId}_${sessionId}`;
      }

      const { data: sessionData, error: sessionError } = await supabaseClient
        .from('talaqqi_sessions')
        .upsert({
          org_id: orgId,
          teacher_name: guruName,
          room_name: roomName,
          is_live: true,
          class_type: classType || 'halaqoh',
          halaqoh_title: halaqohTitle || (classType === 'private' ? 'Kelas Private' : 'Kelas Halaqoh'),
          updated_at: new Date().toISOString()
        })
        .select()
        .single();
      
      if (sessionError) throw sessionError;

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
      const identity = `santri_${santriName.toLowerCase().replace(/[^a-z0-9]/g, '_')}`;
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

    throw new Error('Action tidak valid.');

  } catch (error) {
    return new Response(
      JSON.stringify({ error: error.message }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
    )
  }
})
