import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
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

    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '' 
    )

    // ==========================================
    // 0. AMBIL SERVER LIVEKIT DINAMIS DARI DATABASE
    // ==========================================
    const { data: serverData, error: serverError } = await supabaseClient.rpc(
      'get_organization_servers_rpc',
      { p_org_id: orgId }
    );

    let livekitUrl = '';
    let livekitApiKey = '';
    let livekitApiSecret = '';

    if (serverData && serverData.success === true && serverData.primary_server) {
      livekitUrl = serverData.primary_server.livekit_url;
      livekitApiKey = serverData.primary_server.livekit_api_key;
      livekitApiSecret = serverData.primary_server.livekit_api_secret;
    } else {
      // Fallback default LiveKit Cloud Singapore jika tidak ada di DB
      livekitUrl = 'wss://waslapp-q3ms9266.livekit.cloud';
      livekitApiKey = 'API3VTypiDxqVns';
      livekitApiSecret = 'yb4OICnsft1kYuV0N6ObUS49ffysY3U0fiLsb7KXKQIB';
    }

    if (!livekitUrl || !livekitApiKey || !livekitApiSecret) {
      throw new Error('Gagal mendapatkan kredensial Server LiveKit');
    }

    // ==========================================
    // 1. ALUR GURU: MEMBUKA KELAS
    // ==========================================
    if (action === 'start_class') {
      if (!guruName) throw new Error('guruName wajib diisi');

      const sessionId = crypto.randomUUID().replace(/-/g, '').substring(0, 8);
      const roomName = `halaqoh_${orgId}_${sessionId}`;

      const { data: sessionData, error: sessionError } = await supabaseClient
        .from('talaqqi_sessions')
        .upsert({
          org_id: orgId,
          teacher_name: guruName,
          room_name: roomName,
          is_live: true,
          class_type: classType || 'halaqoh',
          halaqoh_title: halaqohTitle || 'Kelas Halaqoh',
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

      const { data: sessionData, error: sessionError } = await supabaseClient
        .from('talaqqi_sessions')
        .select('room_name, is_live')
        .eq('org_id', orgId)
        .eq('is_live', true)
        .single();
        
      if (sessionError || !sessionData || !sessionData.is_live) {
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
