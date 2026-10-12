const express = require('express');
const cors = require('cors');
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');
const dotenv = require('dotenv');
const { createClient } = require('@supabase/supabase-js');

dotenv.config();

const app = express();
const PORT = process.env.PORT || 3000;

// Data directory & fallback store file
const DATA_DIR = path.join(__dirname, 'data');
if (!fs.existsSync(DATA_DIR)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
}
const STORE_PATH = path.join(DATA_DIR, 'store.json');

// Default initial state
const defaultState = {
    servers: [
        {
            id: 'srv-1',
            name: 'VPS Cluster Jakarta 01',
            livekit_url: 'wss://livekit-jkt1.wasl.id',
            livekit_api_key: 'LK_KEY_JKT01',
            livekit_api_secret: 'LK_SECRET_JKT01_XYZ',
            is_primary: true,
            priority: 1,
            status: 'online',
            max_capacity: 20
        },
        {
            id: 'srv-2',
            name: 'VPS Failover Singapore 01',
            livekit_url: 'wss://livekit-sg1.wasl.id',
            livekit_api_key: 'LK_KEY_SG01',
            livekit_api_secret: 'LK_SECRET_SG01_XYZ',
            is_primary: false,
            priority: 2,
            status: 'online',
            max_capacity: 25
        }
    ],
    batches: [
        {
            id: 'batch-1',
            batch_name: 'Batch 01 - Ustadz Personal (Exclusive)',
            package_type: 'personal',
            primary_server_id: 'srv-1',
            backup_server_ids: ['srv-2'],
            max_slots: 20,
            is_open: true
        }
    ],
    organizations: [
        {
            id: 'org-1',
            batch_id: 'batch-1',
            name: "Ma'had Tahfidz Al-Falah",
            org_type: 'lembaga',
            package_type: 'lembaga_5',
            pic_name: 'Ustadz Ahmad Fadhil',
            pic_phone: '628123456789',
            max_teachers: 5,
            teacher_code: 'GURU-ALFALAH-782',
            student_code: 'SANTRI-ALFALAH-991',
            expired_at: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
            is_active: true,
            bound_teachers_count: 2
        }
    ],
    devices: [
        {
            id: 'dev-1',
            org_id: 'org-1',
            org_name: "Ma'had Tahfidz Al-Falah",
            device_id: 'AND-99A82-SAMSUNG_S23',
            is_active: true,
            bound_at: new Date().toLocaleDateString('id-ID')
        },
        {
            id: 'dev-2',
            org_id: 'org-1',
            org_name: "Ma'had Tahfidz Al-Falah",
            device_id: 'IOS-11F02-IPHONE_14_PRO',
            is_active: true,
            bound_at: new Date().toLocaleDateString('id-ID')
        }
    ]
};

// Load local store
function loadLocalStore() {
    try {
        if (fs.existsSync(STORE_PATH)) {
            const raw = fs.readFileSync(STORE_PATH, 'utf8');
            return JSON.parse(raw);
        }
    } catch (err) {
        console.error('[Store] Error reading store.json:', err.message);
    }
    saveLocalStore(defaultState);
    return JSON.parse(JSON.stringify(defaultState));
}

function saveLocalStore(data) {
    try {
        fs.writeFileSync(STORE_PATH, JSON.stringify(data, null, 2), 'utf8');
    } catch (err) {
        console.error('[Store] Error saving store.json:', err.message);
    }
}

let memoryState = loadLocalStore();

// Supabase Client Management (Local Super Admin strictly uses Service Role Key)
let supabaseClient = null;
let supabaseConfig = {
    url: process.env.SUPABASE_URL || '',
    key: process.env.SUPABASE_SERVICE_ROLE_KEY || ''
};

function isAnonKey(key) {
    if (!key || typeof key !== 'string') return false;
    try {
        const parts = key.split('.');
        if (parts.length >= 2) {
            const payload = JSON.parse(Buffer.from(parts[1], 'base64').toString('utf8'));
            return payload.role === 'anon';
        }
    } catch (_) {}
    return false;
}

function initSupabase(url, key) {
    if (url && key && url.startsWith('http')) {
        if (isAnonKey(key)) {
            console.warn('⚠️  [Supabase Warning] Kunci yang terpasang terdeteksi sebagai ANON KEY (Public).');
            console.warn('⚠️  Admin Dashboard lokal memerlukan SERVICE_ROLE KEY agar memiliki hak akses penuh bypass RLS.');
        }
        try {
            supabaseClient = createClient(url, key, {
                auth: { persistSession: false, autoRefreshToken: false }
            });
            supabaseConfig = { url, key };
            console.log('[Supabase] Initialized client for:', url, isAnonKey(key) ? '(Warning: Anon Key)' : '(Service Role Key)');
            return true;
        } catch (e) {
            console.error('[Supabase] Init error:', e.message);
            supabaseClient = null;
        }
    } else {
        supabaseClient = null;
    }
    return false;
}

if (supabaseConfig.url && supabaseConfig.key) {
    initSupabase(supabaseConfig.url, supabaseConfig.key);
}

// Generate Secure Random Codes
function generateSecureCode(prefix = '', type = 'teacher') {
    const chars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    const tag = type === 'teacher' ? 'GURU' : 'SANTRI';
    
    let rand = '';
    const bytes = crypto.randomBytes(6);
    for (let i = 0; i < 6; i++) {
        rand += chars[bytes[i] % chars.length];
    }
    
    if (prefix && prefix.trim().length > 0) {
        const clean = prefix.trim().toUpperCase().replace(/[^A-Z0-9]/g, '').substring(0, 8);
        return `${tag}-${clean}-${rand}`;
    }
    
    return `${tag}-${rand.substring(0, 3)}-${rand.substring(3, 6)}`;
}

// Fetch Remote Data from Supabase if connected
async function fetchFromSupabase() {
    if (!supabaseClient) return false;
    try {
        const [srvRes, batchRes, orgRes, codeRes, devRes] = await Promise.all([
            supabaseClient.from('servers').select('*').order('priority', { ascending: true }),
            supabaseClient.from('batches').select('*').order('created_at', { ascending: false }),
            supabaseClient.from('organizations').select('*').order('created_at', { ascending: false }),
            supabaseClient.from('organization_codes').select('*'),
            supabaseClient.from('teacher_devices').select('*').order('bound_at', { ascending: false })
        ]);

        if (srvRes.data && srvRes.data.length > 0) {
            memoryState.servers = srvRes.data;
        }
        if (batchRes.data && batchRes.data.length > 0) {
            memoryState.batches = batchRes.data;
        }
        if (orgRes.data && orgRes.data.length > 0) {
            const codeMap = {};
            if (codeRes.data) {
                codeRes.data.forEach(c => { codeMap[c.org_id] = c; });
            }
            const devCounts = {};
            if (devRes.data) {
                devRes.data.forEach(d => {
                    devCounts[d.org_id] = (devCounts[d.org_id] || 0) + (d.is_active ? 1 : 0);
                });
            }

            memoryState.organizations = orgRes.data.map(o => ({
                ...o,
                teacher_code: codeMap[o.id]?.teacher_code || 'GURU-SYNC-AUTO',
                student_code: codeMap[o.id]?.student_code || 'SANTRI-SYNC-AUTO',
                bound_teachers_count: devCounts[o.id] || 0
            }));
        }
        if (devRes.data) {
            const orgMap = {};
            memoryState.organizations.forEach(o => { orgMap[o.id] = o.name; });
            memoryState.devices = devRes.data.map(d => ({
                ...d,
                org_name: orgMap[d.org_id] || 'Lembaga'
            }));
        }

        saveLocalStore(memoryState);
        return true;
    } catch (err) {
        console.error('[Supabase] Fetch error:', err.message);
        return false;
    }
}

// Push All Data to Supabase (Safe Insert / Update without onConflict error)
async function pushAllToSupabase() {
    if (!supabaseClient) throw new Error('Supabase client tidak terhubung.');

    console.log('[Supabase Sync] Starting full sync to Supabase Cloud...');

    // 1. Sync Servers
    for (const srv of memoryState.servers) {
        const payload = {
            name: srv.name,
            livekit_url: srv.livekit_url,
            livekit_api_key: srv.livekit_api_key || 'LK_KEY',
            livekit_api_secret: srv.livekit_api_secret || 'LK_SECRET',
            is_primary: srv.is_primary ?? true,
            priority: srv.priority || 1,
            status: srv.status || 'online',
            max_capacity: srv.max_capacity || 20
        };

        const { data: existingSrv } = await supabaseClient.from('servers').select('id').eq('name', srv.name).maybeSingle();
        if (existingSrv) {
            srv.id = existingSrv.id;
            await supabaseClient.from('servers').update(payload).eq('id', existingSrv.id);
        } else {
            const { data: inserted, error } = await supabaseClient.from('servers').insert(payload).select().single();
            if (inserted) srv.id = inserted.id;
            if (error) console.warn('[Supabase Sync] Insert server error:', error.message);
        }
    }

    // Refresh remote servers
    const { data: remoteServers } = await supabaseClient.from('servers').select('*');
    if (remoteServers && remoteServers.length > 0) {
        memoryState.servers = remoteServers;
    }
    const defaultPrimaryId = memoryState.servers[0]?.id || null;

    // 2. Sync Batches
    for (const batch of memoryState.batches) {
        const primaryId = memoryState.servers.find(s => s.id === batch.primary_server_id)?.id || defaultPrimaryId;
        const payload = {
            batch_name: batch.batch_name,
            package_type: batch.package_type || 'personal',
            primary_server_id: primaryId,
            max_slots: batch.max_slots || 20,
            is_open: batch.is_open ?? true
        };

        const { data: existingBatch } = await supabaseClient.from('batches').select('id').eq('batch_name', batch.batch_name).maybeSingle();
        if (existingBatch) {
            batch.id = existingBatch.id;
            await supabaseClient.from('batches').update(payload).eq('id', existingBatch.id);
        } else {
            const { data: inserted, error } = await supabaseClient.from('batches').insert(payload).select().single();
            if (inserted) batch.id = inserted.id;
            if (error) console.warn('[Supabase Sync] Insert batch error:', error.message);
        }
    }

    // Refresh remote batches
    const { data: remoteBatches } = await supabaseClient.from('batches').select('*');
    if (remoteBatches && remoteBatches.length > 0) {
        memoryState.batches = remoteBatches;
    }
    const defaultBatchId = memoryState.batches[0]?.id || null;

    // 3. Sync Organizations & Codes
    for (const org of memoryState.organizations) {
        const targetBatchId = memoryState.batches.find(b => b.id === org.batch_id)?.id || defaultBatchId;
        const orgPayload = {
            batch_id: targetBatchId,
            name: org.name,
            org_type: org.org_type || 'lembaga',
            package_type: org.package_type || 'personal',
            pic_name: org.pic_name || 'Admin',
            pic_phone: org.pic_phone || '62800000000',
            max_teachers: org.max_teachers || 1,
            expired_at: org.expired_at || new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
            is_active: org.is_active ?? true
        };

        const { data: existingOrg } = await supabaseClient.from('organizations').select('id').eq('name', org.name).maybeSingle();
        let targetOrgId = null;

        if (existingOrg) {
            targetOrgId = existingOrg.id;
            org.id = existingOrg.id;
            await supabaseClient.from('organizations').update(orgPayload).eq('id', existingOrg.id);
        } else {
            const { data: inserted, error: orgErr } = await supabaseClient.from('organizations').insert(orgPayload).select().single();
            if (inserted) {
                targetOrgId = inserted.id;
                org.id = inserted.id;
            }
            if (orgErr) console.warn('[Supabase Sync] Insert org error:', orgErr.message);
        }

        if (targetOrgId && org.teacher_code && org.student_code) {
            const { data: existingCode } = await supabaseClient.from('organization_codes').select('id').eq('org_id', targetOrgId).maybeSingle();
            if (existingCode) {
                await supabaseClient.from('organization_codes').update({
                    teacher_code: org.teacher_code,
                    student_code: org.student_code
                }).eq('id', existingCode.id);
            } else {
                await supabaseClient.from('organization_codes').insert({
                    org_id: targetOrgId,
                    teacher_code: org.teacher_code,
                    student_code: org.student_code
                });
            }
        }
    }

    saveLocalStore(memoryState);
    console.log('[Supabase Sync] Sync complete!');
    return true;
}

// Middleware
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(express.static(path.join(__dirname, 'public')));

// EJS View Engine
app.set('view engine', 'ejs');
app.set('views', path.join(__dirname, 'views'));

// ==============================================================================
// ROUTES
// ==============================================================================

// Main Dashboard Page
app.get('/', async (req, res) => {
    if (supabaseClient) {
        await fetchFromSupabase();
    }
    const isConnected = !!supabaseClient;
    res.render('index', {
        state: memoryState,
        supabaseConfig,
        isConnected
    });
});

// API: Get Status & Config
app.get('/api/status', (req, res) => {
    res.json({
        success: true,
        isConnected: !!supabaseClient,
        supabaseUrl: supabaseConfig.url,
        stats: {
            serversCount: memoryState.servers.length,
            batchesCount: memoryState.batches.length,
            organizationsCount: memoryState.organizations.length,
            devicesCount: memoryState.devices.length
        }
    });
});

// API: Save Supabase Credentials (Strictly Service Role Key)
app.post('/api/config', async (req, res) => {
    const { url, key } = req.body;
    if (!url || !key) {
        return res.status(400).json({ success: false, message: 'URL dan Key harus diisi.' });
    }

    if (isAnonKey(key)) {
        return res.status(400).json({
            success: false,
            message: '⚠️ PERINGATAN: Kunci yang Anda masukkan adalah Anon Key (Public), bukan Service Role Key! Silakan buka Supabase Dashboard > Project Settings > API > service_role (secret) dan masukkan key tersebut.'
        });
    }

    try {
        const testClient = createClient(url, key, { auth: { persistSession: false } });
        const { data, error } = await testClient.from('organizations').select('id').limit(1);
        if (error) {
            return res.status(400).json({
                success: false,
                message: `Koneksi Supabase gagal: ${error.message}. Pastikan schema SQL sudah dijalankan.`
            });
        }

        initSupabase(url, key);

        // Update .env file (Hanya simpan SUPABASE_SERVICE_ROLE_KEY)
        const envContent = `PORT=${PORT}\nSUPABASE_URL=${url}\nSUPABASE_SERVICE_ROLE_KEY=${key}\n`;
        fs.writeFileSync(path.join(__dirname, '.env'), envContent, 'utf8');

        // Fetch data
        await fetchFromSupabase();

        res.json({ success: true, message: 'Supabase Service Role Key berhasil terhubung dan tersimpan di .env lokal!' });
    } catch (err) {
        res.status(500).json({ success: false, message: 'Error: ' + err.message });
    }
});

// API: Sync All to Supabase
app.post('/api/sync', async (req, res) => {
    try {
        if (!supabaseClient) {
            return res.status(400).json({ success: false, message: 'Supabase belum terhubung.' });
        }
        await pushAllToSupabase();
        res.json({ success: true, message: 'Semua data berhasil disinkronkan ke Supabase Cloud!' });
    } catch (err) {
        res.status(500).json({ success: false, message: 'Sync gagal: ' + err.message });
    }
});

// API: Get All Data
app.get('/api/data', async (req, res) => {
    if (supabaseClient) {
        await fetchFromSupabase();
    }
    res.json({ success: true, state: memoryState });
});

// API: Generate Random Dual Codes
app.post('/api/generate-codes', (req, res) => {
    const { prefix } = req.body;
    const teacherCode = generateSecureCode(prefix, 'teacher');
    const studentCode = generateSecureCode(prefix, 'student');
    res.json({ success: true, teacherCode, studentCode });
});

// API: Create / Update Organization
app.post('/api/organizations', async (req, res) => {
    const {
        id,
        name,
        org_type,
        package_type,
        pic_name,
        pic_phone,
        batch_id,
        max_teachers,
        duration,
        prefix,
        teacher_code,
        student_code
    } = req.body;

    if (!name || !pic_name || !pic_phone) {
        return res.status(400).json({ success: false, message: 'Nama lembaga, PIC, dan nomor HP wajib diisi.' });
    }

    let durationDays = 30;
    if (duration === '3_days') durationDays = 3;
    else if (duration === '3_months') durationDays = 90;
    else if (duration === '6_months') durationDays = 180;
    else if (duration === '12_months') durationDays = 365;

    const expiredAt = new Date(Date.now() + durationDays * 24 * 60 * 60 * 1000).toISOString();
    const finalTeacherCode = teacher_code || generateSecureCode(prefix, 'teacher');
    const finalStudentCode = student_code || generateSecureCode(prefix, 'student');
    const orgId = id || `org-${Date.now()}`;

    const newOrg = {
        id: orgId,
        batch_id: batch_id || memoryState.batches[0]?.id || null,
        name: name.trim(),
        org_type: org_type || 'lembaga',
        package_type: package_type || 'personal',
        pic_name: pic_name.trim(),
        pic_phone: pic_phone.trim().replace(/^0/, '62'),
        max_teachers: parseInt(max_teachers) || 1,
        teacher_code: finalTeacherCode,
        student_code: finalStudentCode,
        expired_at: expiredAt,
        is_active: true,
        bound_teachers_count: 0
    };

    // Save to memory/local
    const existingIndex = memoryState.organizations.findIndex(o => o.id === orgId || o.name.toLowerCase() === newOrg.name.toLowerCase());
    if (existingIndex >= 0) {
        memoryState.organizations[existingIndex] = { ...memoryState.organizations[existingIndex], ...newOrg };
    } else {
        memoryState.organizations.unshift(newOrg);
    }
    saveLocalStore(memoryState);

    // Save to Supabase if connected
    if (supabaseClient) {
        try {
            const targetBatchId = memoryState.batches.find(b => b.id === newOrg.batch_id)?.id || null;
            const orgPayload = {
                batch_id: targetBatchId,
                name: newOrg.name,
                org_type: newOrg.org_type,
                package_type: newOrg.package_type,
                pic_name: newOrg.pic_name,
                pic_phone: newOrg.pic_phone,
                max_teachers: newOrg.max_teachers,
                expired_at: newOrg.expired_at,
                is_active: true
            };

            const { data: existingOrg } = await supabaseClient.from('organizations').select('id').eq('name', newOrg.name).maybeSingle();
            let targetOrgId = null;

            if (existingOrg) {
                targetOrgId = existingOrg.id;
                newOrg.id = existingOrg.id;
                await supabaseClient.from('organizations').update(orgPayload).eq('id', existingOrg.id);
            } else {
                const { data: inserted, error: orgErr } = await supabaseClient.from('organizations').insert(orgPayload).select().single();
                if (inserted) {
                    targetOrgId = inserted.id;
                    newOrg.id = inserted.id;
                }
                if (orgErr) console.warn('[Supabase API] Insert org error:', orgErr.message);
            }

            if (targetOrgId) {
                const { data: existingCode } = await supabaseClient.from('organization_codes').select('id').eq('org_id', targetOrgId).maybeSingle();
                if (existingCode) {
                    await supabaseClient.from('organization_codes').update({
                        teacher_code: finalTeacherCode,
                        student_code: finalStudentCode
                    }).eq('id', existingCode.id);
                } else {
                    await supabaseClient.from('organization_codes').insert({
                        org_id: targetOrgId,
                        teacher_code: finalTeacherCode,
                        student_code: finalStudentCode
                    });
                }
            }
        } catch (e) {
            console.warn('[Supabase] Org save warning:', e.message);
        }
    }

    res.json({ success: true, message: `Pendaftaran ${newOrg.name} berhasil disimpan!`, organization: newOrg });
});

// API: Delete Organization
app.delete('/api/organizations/:id', async (req, res) => {
    const orgId = req.params.id;
    memoryState.organizations = memoryState.organizations.filter(o => o.id !== orgId);
    memoryState.devices = memoryState.devices.filter(d => d.org_id !== orgId);
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            await supabaseClient.from('organizations').delete().eq('id', orgId);
        } catch (e) {
            console.error('[Supabase] Delete org error:', e.message);
        }
    }

    res.json({ success: true, message: 'Organisasi berhasil dihapus.' });
});

// API: Create / Update Server
app.post('/api/servers', async (req, res) => {
    const { id, name, livekit_url, livekit_api_key, livekit_api_secret, is_primary, priority, status, max_capacity } = req.body;
    if (!name || !livekit_url) {
        return res.status(400).json({ success: false, message: 'Nama dan URL LiveKit wajib diisi.' });
    }

    const srvId = id || `srv-${Date.now()}`;
    const existing = memoryState.servers.find(s => s.id === srvId);
    const newSrv = {
        id: srvId,
        name: name.trim(),
        livekit_url: livekit_url.trim(),
        livekit_api_key: livekit_api_key?.trim() || existing?.livekit_api_key || 'LK_KEY',
        livekit_api_secret: livekit_api_secret?.trim() || existing?.livekit_api_secret || 'LK_SECRET',
        is_primary: is_primary === true || is_primary === 'true',
        priority: parseInt(priority) || 1,
        status: status || existing?.status || 'online',
        max_capacity: parseInt(max_capacity) || 20
    };

    const idx = memoryState.servers.findIndex(s => s.id === srvId);
    if (idx >= 0) memoryState.servers[idx] = newSrv;
    else memoryState.servers.push(newSrv);
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            const payload = {
                name: newSrv.name,
                livekit_url: newSrv.livekit_url,
                livekit_api_key: newSrv.livekit_api_key,
                livekit_api_secret: newSrv.livekit_api_secret,
                is_primary: newSrv.is_primary,
                priority: newSrv.priority,
                status: newSrv.status,
                max_capacity: newSrv.max_capacity
            };

            const { data: existingSrv } = await supabaseClient.from('servers').select('id').eq('name', newSrv.name).maybeSingle();
            if (existingSrv) {
                newSrv.id = existingSrv.id;
                await supabaseClient.from('servers').update(payload).eq('id', existingSrv.id);
            } else {
                const { data: inserted, error: srvErr } = await supabaseClient.from('servers').insert(payload).select().single();
                if (inserted) newSrv.id = inserted.id;
                if (srvErr) console.warn('[Supabase API] Insert server error:', srvErr.message);
            }
        } catch (e) {
            console.warn('[Supabase] Server save warning:', e.message);
        }
    }

    res.json({ success: true, message: `Server ${newSrv.name} berhasil disimpan!`, server: newSrv });
});

// API: Toggle Server Status (Online <-> Offline)
app.post('/api/servers/:id/toggle-status', async (req, res) => {
    const srvId = req.params.id;
    const srv = memoryState.servers.find(s => s.id === srvId);
    if (!srv) {
        return res.status(404).json({ success: false, message: 'Server tidak ditemukan.' });
    }

    srv.status = srv.status === 'online' ? 'offline' : 'online';
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            await supabaseClient.from('servers').update({ status: srv.status }).eq('id', srvId);
        } catch (e) {
            console.warn('[Supabase] Toggle status warning:', e.message);
        }
    }

    res.json({
        success: true,
        message: `Status server ${srv.name} diubah menjadi ${srv.status.toUpperCase()}!`,
        status: srv.status
    });
});

// API: Delete Server
app.delete('/api/servers/:id', async (req, res) => {
    const srvId = req.params.id;
    memoryState.servers = memoryState.servers.filter(s => s.id !== srvId);
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            await supabaseClient.from('servers').delete().eq('id', srvId);
        } catch (e) {
            console.error('[Supabase] Delete server error:', e.message);
        }
    }

    res.json({ success: true, message: 'Server berhasil dihapus.' });
});

// API: Create / Update Batch
app.post('/api/batches', async (req, res) => {
    const { id, batch_name, package_type, primary_server_id, backup_server_ids, max_slots } = req.body;
    if (!batch_name) {
        return res.status(400).json({ success: false, message: 'Nama batch wajib diisi.' });
    }

    const batchId = id || `batch-${Date.now()}`;
    const newBatch = {
        id: batchId,
        batch_name: batch_name.trim(),
        package_type: package_type || 'personal',
        primary_server_id: primary_server_id || memoryState.servers[0]?.id || null,
        backup_server_ids: Array.isArray(backup_server_ids) ? backup_server_ids : [],
        max_slots: parseInt(max_slots) || 20,
        is_open: true
    };

    const idx = memoryState.batches.findIndex(b => b.id === batchId);
    if (idx >= 0) memoryState.batches[idx] = newBatch;
    else memoryState.batches.push(newBatch);
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            const payload = {
                batch_name: newBatch.batch_name,
                package_type: newBatch.package_type,
                primary_server_id: newBatch.primary_server_id,
                max_slots: newBatch.max_slots,
                is_open: true
            };

            const { data: existingBatch } = await supabaseClient.from('batches').select('id').eq('batch_name', newBatch.batch_name).maybeSingle();
            if (existingBatch) {
                newBatch.id = existingBatch.id;
                await supabaseClient.from('batches').update(payload).eq('id', existingBatch.id);
            } else {
                const { data: inserted, error: batchErr } = await supabaseClient.from('batches').insert(payload).select().single();
                if (inserted) newBatch.id = inserted.id;
                if (batchErr) console.warn('[Supabase API] Insert batch error:', batchErr.message);
            }
        } catch (e) {
            console.warn('[Supabase] Batch save warning:', e.message);
        }
    }

    res.json({ success: true, message: `Batch ${newBatch.batch_name} berhasil dibuat!`, batch: newBatch });
});

// API: Delete Batch
app.delete('/api/batches/:id', async (req, res) => {
    const batchId = req.params.id;
    memoryState.batches = memoryState.batches.filter(b => b.id !== batchId);
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            await supabaseClient.from('batches').delete().eq('id', batchId);
        } catch (e) {
            console.error('[Supabase] Delete batch error:', e.message);
        }
    }

    res.json({ success: true, message: 'Batch berhasil dihapus.' });
});

// API: Unbind Device
app.post('/api/devices/unbind', async (req, res) => {
    const { device_id, org_id } = req.body;
    memoryState.devices = memoryState.devices.filter(d => !(d.device_id === device_id && d.org_id === org_id));
    
    // Decrement count
    const org = memoryState.organizations.find(o => o.id === org_id);
    if (org && org.bound_teachers_count > 0) {
        org.bound_teachers_count--;
    }
    saveLocalStore(memoryState);

    if (supabaseClient) {
        try {
            await supabaseClient.from('teacher_devices').delete().eq('device_id', device_id).eq('org_id', org_id);
        } catch (e) {
            console.error('[Supabase] Device unbind error:', e.message);
        }
    }

    res.json({ success: true, message: 'Hardware device berhasil di-reset / unbind!' });
});

app.listen(PORT, () => {
    console.log(`\n======================================================`);
    console.log(`🚀 WASL SUPER ADMIN SERVER RUNNING ON: http://localhost:${PORT}`);
    console.log(`======================================================\n`);
});
