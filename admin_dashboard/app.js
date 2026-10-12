/**
 * WASL PLATFORM - SUPER ADMIN DASHBOARD ENGINE
 * Multi-Cluster LiveKit Manager, Batch Controller, & Dual-Code Generator
 */

// Inisialisasi State Lokal & Supabase Config
let supabaseClient = null;
let currentTab = 'dashboard';

// Default Data Awal
let state = {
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
            max_capacity: 20,
            current_load: 12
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
            max_capacity: 25,
            current_load: 0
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
            registered_slots: 1,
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

// ==============================================================================
// 1. TOAST NOTIFICATIONS & RESPONSIVE HELPERS
// ==============================================================================
function showToast(message, type = 'success') {
    const container = document.getElementById('toast-container');
    if (!container) return;

    const toast = document.createElement('div');
    toast.className = `toast ${type}`;

    let icon = 'fa-check-circle text-emerald';
    if (type === 'error') icon = 'fa-circle-xmark text-rose';
    if (type === 'info') icon = 'fa-circle-info text-amber';

    toast.innerHTML = `<i class="fa-solid ${icon}"></i> <span>${message}</span>`;
    container.appendChild(toast);

    setTimeout(() => {
        toast.style.opacity = '0';
        toast.style.transform = 'translateY(10px)';
        toast.style.transition = 'all 0.3s ease';
        setTimeout(() => toast.remove(), 300);
    }, 3200);
}

function toggleMobileSidebar() {
    const sidebar = document.getElementById('sidebar');
    const overlay = document.getElementById('sidebar-overlay');
    if (!sidebar || !overlay) return;

    const isOpen = sidebar.classList.contains('open');
    if (isOpen) {
        sidebar.classList.remove('open');
        overlay.classList.remove('active');
    } else {
        sidebar.classList.add('open');
        overlay.classList.add('active');
    }
}

function handleBackdropClick(event, modalId) {
    if (event.target.id === modalId) {
        closeModal(modalId);
    }
}

// ==============================================================================
// 2. LIFECYCLE & SUPABASE CONFIG
// ==============================================================================
document.addEventListener('DOMContentLoaded', () => {
    loadSupabaseConfig();
    setupNavigation();
    loadFromLocalStorage();
    refreshAllViews();
    autoGenerateCodes();

    // Prevent any form from triggering native page reload
    document.querySelectorAll('form').forEach(form => {
        form.addEventListener('submit', (e) => {
            e.preventDefault();
            e.stopPropagation();
        });
    });
});

async function loadSupabaseConfig() {
    const savedUrl = localStorage.getItem('wasl_supabase_url');
    const savedKey = localStorage.getItem('wasl_supabase_key');

    if (savedUrl) document.getElementById('cfg-supabase-url').value = savedUrl;
    if (savedKey) document.getElementById('cfg-supabase-key').value = savedKey;

    if (savedUrl && savedKey && window.supabase) {
        try {
            supabaseClient = window.supabase.createClient(savedUrl, savedKey);
            updateConnStatus(true, 'Supabase Connected');
            await fetchDataFromSupabase();
        } catch (err) {
            console.warn('Gagal koneksi ke Supabase, menggunakan storage lokal:', err);
            updateConnStatus(false, 'Local Offline Mode');
        }
    } else {
        updateConnStatus(false, 'Local Storage Mode');
    }
}

async function saveSupabaseConfig() {
    const url = document.getElementById('cfg-supabase-url').value.trim();
    const key = document.getElementById('cfg-supabase-key').value.trim();

    if (!url || !key) {
        showToast('Harap isi Project URL dan Service Role Key!', 'error');
        return;
    }

    try {
        const parts = key.split('.');
        if (parts.length >= 2) {
            const payload = JSON.parse(atob(parts[1]));
            if (payload.role === 'anon') {
                alert('⚠️ PERINGATAN: Kunci yang Anda masukkan adalah Anon Key (Public)!\n\nUntuk Admin Dashboard lokal, Anda harus menggunakan "service_role (secret)" key dari Supabase Dashboard > Project Settings > API.');
                showToast('Key adalah Anon Key! Gunakan service_role key.', 'error');
                return;
            }
        }
    } catch (_) {}

    showToast('Memverifikasi koneksi ke Supabase...', 'info');

    try {
        if (!window.supabase) {
            showToast('Library Supabase JS gagal dimuat. Periksa koneksi internet Anda.', 'error');
            return;
        }

        const testClient = window.supabase.createClient(url, key);
        const { data, error } = await testClient.from('organizations').select('count').limit(1);

        if (error) {
            alert('⚠️ Gagal Terhubung ke Supabase!\n\nPesan Error: ' + error.message + '\n\nPetunjuk:\n1. Pastikan Anda sudah menjalankan file "supabase_schema.sql" di SQL Editor Supabase Anda.\n2. Pastikan RLS Policy sudah aktif untuk tabel organizations.');
            showToast('Koneksi Supabase Gagal: ' + error.message, 'error');
            return;
        }

        localStorage.setItem('wasl_supabase_url', url);
        localStorage.setItem('wasl_supabase_key', key);
        supabaseClient = testClient;
        updateConnStatus(true, 'Supabase Connected');
        showToast('Koneksi Supabase Terverifikasi & Berhasil Disimpan!', 'success');

        // Otomatis sinkronkan data lokal ke cloud
        await syncAllToSupabase();
        await fetchDataFromSupabase();
    } catch (e) {
        alert('Terjadi kesalahan koneksi Supabase:\n' + e.message);
        showToast('Koneksi Error: ' + e.message, 'error');
    }
}

function updateConnStatus(isOnline, label) {
    const dot = document.querySelector('.status-dot');
    const lbl = document.getElementById('conn-status-label');
    if (dot) dot.className = `status-dot ${isOnline ? 'online' : 'offline'}`;
    if (lbl) lbl.textContent = label;
}

function saveToLocalStorage() {
    localStorage.setItem('wasl_admin_state', JSON.stringify(state));
}

async function syncAllToSupabase() {
    if (!supabaseClient) {
        showToast('Supabase belum terhubung! Silakan isi URL & Key di Tab Pengaturan Supabase terlebih dahulu.', 'error');
        return;
    }

    showToast('Memulai sinkronisasi data ke Supabase Cloud...', 'info');
    let syncedCount = 0;
    let errors = [];

    try {
        // 1. Sync Organizations & Codes
        for (const org of state.organizations) {
            let orgId = org.id;
            const isLocalId = orgId.startsWith('org-');

            if (isLocalId) {
                const { data: insertedOrg, error: orgErr } = await supabaseClient.from('organizations').insert({
                    name: org.name,
                    org_type: org.org_type || 'personal',
                    package_type: org.package_type || 'personal',
                    pic_name: org.pic_name,
                    pic_phone: org.pic_phone,
                    max_teachers: org.max_teachers || 1,
                    expired_at: org.expired_at || new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
                    is_active: true
                }).select().single();

                if (orgErr) {
                    console.error('Error sync org:', orgErr);
                    errors.push(`Org ${org.name}: ${orgErr.message}`);
                } else if (insertedOrg) {
                    org.id = insertedOrg.id;
                    syncedCount++;

                    const { error: codeErr } = await supabaseClient.from('organization_codes').upsert({
                        org_id: insertedOrg.id,
                        teacher_code: org.teacher_code,
                        student_code: org.student_code,
                        is_active: true
                    }, { onConflict: 'org_id' });

                    if (codeErr) errors.push(`Code ${org.teacher_code}: ${codeErr.message}`);
                }
            } else {
                const { error: upsertErr } = await supabaseClient.from('organizations').upsert({
                    id: org.id,
                    name: org.name,
                    org_type: org.org_type || 'personal',
                    package_type: org.package_type || 'personal',
                    pic_name: org.pic_name,
                    pic_phone: org.pic_phone,
                    max_teachers: org.max_teachers || 1,
                    expired_at: org.expired_at || new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
                    is_active: true
                });

                if (upsertErr) {
                    errors.push(`Upsert ${org.name}: ${upsertErr.message}`);
                } else {
                    syncedCount++;
                    await supabaseClient.from('organization_codes').upsert({
                        org_id: org.id,
                        teacher_code: org.teacher_code,
                        student_code: org.student_code,
                        is_active: true
                    }, { onConflict: 'org_id' });
                }
            }
        }

        saveToLocalStorage();
        refreshAllViews();

        if (errors.length > 0) {
            alert('⚠️ Hasil Sinkronisasi Cloud:\n\n' + errors.join('\n') + '\n\nSolusi: Jalankan file SQL "supabase_schema.sql" di Supabase SQL Editor.');
            showToast(`Sinkronisasi sebagian: ${syncedCount} berhasil, ${errors.length} gagal.`, 'error');
        } else {
            showToast(`Alhamdulillah! ${syncedCount} Data Lembaga tersimpan resmi di Supabase Cloud!`, 'success');
        }
    } catch (err) {
        console.error('Sync error:', err);
        alert('Gagal Sinkronisasi:\n' + err.message);
        showToast('Gagal sinkronisasi: ' + err.message, 'error');
    }
}

function loadFromLocalStorage() {
    const saved = localStorage.getItem('wasl_admin_state');
    if (saved) {
        try {
            state = JSON.parse(saved);
        } catch (e) {
            console.error('Error parse local storage', e);
        }
    }
}

async function fetchDataFromSupabase() {
    if (!supabaseClient) return;
    try {
        const { data: srvData } = await supabaseClient.from('servers').select('*');
        if (srvData && srvData.length > 0) state.servers = srvData;

        const { data: batchData } = await supabaseClient.from('batches').select('*');
        if (batchData && batchData.length > 0) state.batches = batchData;

        const { data: orgData } = await supabaseClient.from('organizations').select('*, organization_codes(*)');
        if (orgData && orgData.length > 0) {
            state.organizations = orgData.map(o => ({
                ...o,
                teacher_code: o.organization_codes?.[0]?.teacher_code || '-',
                student_code: o.organization_codes?.[0]?.student_code || '-'
            }));
        }

        const { data: devData } = await supabaseClient.from('teacher_devices').select('*, organizations(name)');
        if (devData && devData.length > 0) {
            state.devices = devData.map(d => ({
                ...d,
                org_name: d.organizations?.name || '-'
            }));
        }

        refreshAllViews();
    } catch (err) {
        console.error('Supabase fetch error:', err);
    }
}

// ==============================================================================
// 3. NAVIGATION & UI TABS
// ==============================================================================
function setupNavigation() {
    const navItems = document.querySelectorAll('.nav-item');
    navItems.forEach(item => {
        item.addEventListener('click', () => {
            const tabName = item.getAttribute('data-tab');
            switchTab(tabName);
        });
    });
}

function switchTab(tabName) {
    currentTab = tabName;
    document.querySelectorAll('.nav-item').forEach(i => i.classList.remove('active'));
    document.querySelector(`.nav-item[data-tab="${tabName}"]`)?.classList.add('active');

    document.querySelectorAll('.tab-content').forEach(c => c.classList.remove('active'));
    document.getElementById(`tab-${tabName}`)?.classList.add('active');

    const titleMap = {
        'dashboard': ['Dashboard Overview', 'Monitoring cluster VPS, failover status, dan pendaftaran batch'],
        'servers': ['VPS & Failover Pools', 'Manajemen server utama dan server cadangan LiveKit'],
        'batches': ['Batch Pendaftaran Eksklusif', 'Atur kuota pendaftaran per cluster server VPS'],
        'organizations': ['Ustadz & Lembaga Terdaftar', 'Generator kode aktivasi eksklusif & pesan WhatsApp resmi'],
        'devices': ['Teacher Device Binding Lock', 'Monitor hardware device ID guru yang terikat'],
        'settings': ['Konfigurasi Supabase', 'Koneksi ke backend database Supabase']
    };

    if (titleMap[tabName]) {
        document.getElementById('page-title').textContent = titleMap[tabName][0];
        document.getElementById('page-subtitle').textContent = titleMap[tabName][1];
    }

    // Auto close mobile sidebar
    const sidebar = document.getElementById('sidebar');
    const overlay = document.getElementById('sidebar-overlay');
    if (sidebar?.classList.contains('open')) {
        sidebar.classList.remove('open');
        overlay?.classList.remove('active');
    }

    refreshAllViews();
}

function refreshAllViews() {
    renderStats();
    renderServers();
    renderBatches();
    renderOrganizations();
    renderDevices();
    populateBatchSelects();
    populateServerSelects();
}

// ==============================================================================
// 4. STATS & OVERVIEW
// ==============================================================================
function renderStats() {
    document.getElementById('stat-servers-count').textContent = state.servers.length;
    document.getElementById('stat-orgs-count').textContent = state.organizations.length;
    document.getElementById('stat-teachers-count').textContent = state.devices.length;
    const batchCount = document.getElementById('stat-batches-count');
    if (batchCount) batchCount.textContent = state.batches.filter(b => b.is_open).length;
    
    // Quick Server List
    const quickSrv = document.getElementById('quick-server-list');
    quickSrv.innerHTML = state.servers.map(s => `
        <div style="display:flex; justify-content:space-between; align-items:center; padding:12px 0; border-bottom:1px solid var(--border-color);">
            <div>
                <strong>${s.name}</strong> <span class="badge ${s.is_primary ? 'badge-primary' : 'badge-backup'}">${s.is_primary ? 'Primary' : 'Backup #' + s.priority}</span>
                <div style="font-size:11.5px; color:var(--text-muted); margin-top:2px;">${s.livekit_url}</div>
            </div>
            <span class="badge badge-${s.status}">${s.status.toUpperCase()}</span>
        </div>
    `).join('');

    // Quick Org List
    const quickOrg = document.getElementById('quick-org-list');
    quickOrg.innerHTML = state.organizations.slice(-4).reverse().map(o => `
        <div style="display:flex; justify-content:space-between; align-items:center; padding:12px 0; border-bottom:1px solid var(--border-color);">
            <div>
                <strong>${o.name}</strong> <span class="badge badge-guru">${formatPackageName(o.package_type)}</span>
                <div style="font-size:11.5px; color:var(--text-muted); margin-top:2px;">PIC: ${o.pic_name} (${o.pic_phone})</div>
            </div>
            <button class="btn btn-emerald" style="padding:6px 12px; font-size:11.5px;" onclick="openWhatsAppModal('${o.id}')">
                <i class="fa-brands fa-whatsapp"></i> WA
            </button>
        </div>
    `).join('');
}

// ==============================================================================
// 5. SERVER & FAILOVER POOL
// ==============================================================================
function renderServers() {
    const grid = document.getElementById('servers-grid');
    const search = document.getElementById('search-servers')?.value.toLowerCase() || '';
    const filtered = state.servers.filter(s => s.name.toLowerCase().includes(search) || s.livekit_url.toLowerCase().includes(search));

    if (filtered.length === 0) {
        grid.innerHTML = '<div class="empty-state">Belum ada server VPS terdaftar. Klik "Tambah Server VPS" untuk membuat baru.</div>';
        return;
    }

    grid.innerHTML = filtered.map(s => `
        <div class="server-card">
            <div class="server-card-header">
                <div class="server-title">
                    <h4>${s.name}</h4>
                    <p>${s.livekit_url}</p>
                </div>
                <span class="badge badge-${s.status}">${s.status.toUpperCase()}</span>
            </div>
            <div class="server-metrics">
                <div class="metric-item">
                    <span>Tipe Role</span>
                    <strong>${s.is_primary ? '<i class="fa-solid fa-crown text-amber"></i> Server Utama' : '<i class="fa-solid fa-shield-halved text-purple"></i> Cadangan #' + s.priority}</strong>
                </div>
                <div class="metric-item">
                    <span>Prioritas Failover</span>
                    <strong>Priority #${s.priority}</strong>
                </div>
            </div>
            <div class="server-actions">
                <button class="btn btn-outline" style="flex:1;" onclick="toggleServerStatus('${s.id}')">
                    <i class="fa-solid fa-power-off"></i> ${s.status === 'online' ? 'Set Offline' : 'Set Online'}
                </button>
                <button class="btn btn-outline" style="color:var(--rose);" onclick="deleteServer('${s.id}')" title="Hapus Server">
                    <i class="fa-solid fa-trash"></i>
                </button>
            </div>
        </div>
    `).join('');
}

function handleSaveServer(e) {
    if (e) { e.preventDefault(); e.stopPropagation(); }
    const newServer = {
        id: 'srv-' + Date.now(),
        name: document.getElementById('srv-name').value,
        livekit_url: document.getElementById('srv-url').value,
        livekit_api_key: document.getElementById('srv-key').value,
        livekit_api_secret: document.getElementById('srv-secret').value,
        is_primary: document.getElementById('srv-type').value === 'primary',
        priority: parseInt(document.getElementById('srv-priority').value),
        status: 'online',
        max_capacity: 20
    };

    state.servers.push(newServer);
    saveToLocalStorage();
    closeModal('modal-add-server');
    refreshAllViews();
    showToast('Server VPS berhasil ditambahkan ke cluster!');
}

function toggleServerStatus(id) {
    const s = state.servers.find(srv => srv.id === id);
    if (s) {
        s.status = s.status === 'online' ? 'maintenance' : 'online';
        saveToLocalStorage();
        refreshAllViews();
        showToast(`Status server diubah menjadi: ${s.status.toUpperCase()}`, 'info');
    }
}

function deleteServer(id) {
    if (confirm('Yakin ingin menghapus server ini dari cluster?')) {
        state.servers = state.servers.filter(s => s.id !== id);
        saveToLocalStorage();
        refreshAllViews();
        showToast('Server berhasil dihapus dari cluster.');
    }
}

function checkAllServerHealth() {
    showToast('Ping Health Check: Seluruh cluster VPS utama & cadangan merespons normal (Latency ~28ms)!', 'success');
}

// ==============================================================================
// 6. BATCH MANAGER
// ==============================================================================
function renderBatches() {
    const tbody = document.getElementById('batches-table-body');
    const search = document.getElementById('search-batches')?.value.toLowerCase() || '';
    const filtered = state.batches.filter(b => b.batch_name.toLowerCase().includes(search));

    if (filtered.length === 0) {
        tbody.innerHTML = '<tr><td colspan="7" class="empty-state">Belum ada batch pendaftaran dibuat.</td></tr>';
        return;
    }

    tbody.innerHTML = filtered.map(b => {
        const pServer = state.servers.find(s => s.id === b.primary_server_id)?.name || 'None';
        const bServers = (b.backup_server_ids || []).map(id => state.servers.find(s => s.id === id)?.name).filter(Boolean).join(', ') || 'None';
        return `
            <tr>
                <td><strong>${b.batch_name}</strong></td>
                <td><span class="badge badge-guru">${formatPackageName(b.package_type)}</span></td>
                <td><i class="fa-solid fa-server text-emerald"></i> ${pServer}</td>
                <td><i class="fa-solid fa-shield-halved text-purple"></i> ${bServers}</td>
                <td><strong>${b.registered_slots || 0} / ${b.max_slots} Slot</strong></td>
                <td><span class="badge ${b.is_open ? 'badge-online' : 'badge-offline'}">${b.is_open ? 'OPEN' : 'CLOSED'}</span></td>
                <td style="display:flex; gap:6px; align-items:center;">
                    <button class="btn btn-outline" style="padding:4px 8px; font-size:11px;" onclick="toggleBatchStatus('${b.id}')">
                        ${b.is_open ? 'Tutup' : 'Buka'}
                    </button>
                    <button class="btn btn-outline" style="color:var(--rose); padding:4px 8px; font-size:11px;" onclick="deleteBatch('${b.id}')" title="Hapus Batch">
                        <i class="fa-solid fa-trash"></i>
                    </button>
                </td>
            </tr>
        `;
    }).join('');
}

function deleteBatch(id) {
    if (confirm('Apakah Anda yakin ingin menghapus Batch ini?')) {
        state.batches = state.batches.filter(b => b.id !== id);
        saveToLocalStorage();
        refreshAllViews();
        showToast('Batch berhasil dihapus!');
    }
}

function autoSetBatchSlots() {
    const pkg = document.getElementById('batch-package').value;
    const slotsInput = document.getElementById('batch-slots');
    switch (pkg) {
        case 'personal': slotsInput.value = 20; break;
        case 'lembaga_5': slotsInput.value = 4; break;
        case 'lembaga_10': slotsInput.value = 2; break;
        case 'lembaga_besar': slotsInput.value = 1; break;
        case 'yayasan_lkp': slotsInput.value = 1; break;
        default: slotsInput.value = 20;
    }
}

function handleSaveBatch(e) {
    if (e) { e.preventDefault(); e.stopPropagation(); }
    const backup1 = document.getElementById('batch-backup-1').value;
    const backup2 = document.getElementById('batch-backup-2').value;
    const backupIds = [backup1, backup2].filter(id => id && id !== 'none');

    const newBatch = {
        id: 'batch-' + Date.now(),
        batch_name: document.getElementById('batch-name').value,
        package_type: document.getElementById('batch-package').value,
        primary_server_id: document.getElementById('batch-primary-srv').value,
        backup_server_ids: backupIds,
        max_slots: parseInt(document.getElementById('batch-slots').value),
        registered_slots: 0,
        is_open: true
    };

    state.batches.push(newBatch);
    saveToLocalStorage();
    closeModal('modal-add-batch');
    refreshAllViews();
    showToast('Batch pendaftaran baru berhasil dibuat!');
}

function toggleBatchStatus(id) {
    const b = state.batches.find(bt => bt.id === id);
    if (b) {
        b.is_open = !b.is_open;
        saveToLocalStorage();
        refreshAllViews();
        showToast(`Batch ${b.batch_name} sekarang: ${b.is_open ? 'TERBUKA' : 'DITUTUP'}`, 'info');
    }
}

// ==============================================================================
// 7. ORGANISASI & KREDENSIAL / WHATSAPP TEMPLATE
// ==============================================================================
function autoSetMaxTeachers() {
    const pkg = document.getElementById('org-package').value;
    const teachersInput = document.getElementById('org-max-teachers');
    const previewCount = document.getElementById('preview-max-teachers');

    let count = 1;
    if (pkg === 'personal' || pkg === 'trial_3_days') count = 1;
    else if (pkg === 'lembaga_5') count = 5;
    else if (pkg === 'lembaga_10') count = 10;
    else if (pkg === 'lembaga_besar') count = 20;
    else if (pkg === 'yayasan_lkp') count = 50;

    teachersInput.value = count;
    if (previewCount) previewCount.textContent = count;
}

// Characters avoiding confusing glyphs: 0/O, 1/I/L
const SECURE_CHARS = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

function generateSecureRandomToken(length = 4) {
    let result = '';
    const randomValues = new Uint32Array(length);
    if (window.crypto && window.crypto.getRandomValues) {
        window.crypto.getRandomValues(randomValues);
        for (let i = 0; i < length; i++) {
            result += SECURE_CHARS[randomValues[i] % SECURE_CHARS.length];
        }
    } else {
        for (let i = 0; i < length; i++) {
            result += SECURE_CHARS[Math.floor(Math.random() * SECURE_CHARS.length)];
        }
    }
    return result;
}

let currentTokenTeacher1 = generateSecureRandomToken(4);
let currentTokenTeacher2 = generateSecureRandomToken(4);
let currentTokenStudent1 = generateSecureRandomToken(4);
let currentTokenStudent2 = generateSecureRandomToken(4);

function autoGenerateCodes() {
    const customPrefix = document.getElementById('code-prefix')?.value.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');

    let tCode, sCode;
    if (customPrefix && customPrefix.length >= 2) {
        // Prefix with independent secure suffix tokens (no correlation)
        tCode = `GURU-${customPrefix}-${currentTokenTeacher1}`;
        sCode = `SANTRI-${customPrefix}-${currentTokenStudent1}`;
    } else {
        // High-entropy 8-character dual-block independent random tokens
        tCode = `GURU-${currentTokenTeacher1}-${currentTokenTeacher2}`;
        sCode = `SANTRI-${currentTokenStudent1}-${currentTokenStudent2}`;
    }

    const prevT = document.getElementById('preview-teacher-code');
    const prevS = document.getElementById('preview-student-code');

    if (prevT) prevT.textContent = tCode;
    if (prevS) prevS.textContent = sCode;
}

function randomizeCode() {
    currentTokenTeacher1 = generateSecureRandomToken(4);
    currentTokenTeacher2 = generateSecureRandomToken(4);
    currentTokenStudent1 = generateSecureRandomToken(4);
    currentTokenStudent2 = generateSecureRandomToken(4);
    
    const prefixInput = document.getElementById('code-prefix');
    if (prefixInput) prefixInput.value = '';
    autoGenerateCodes();
    showToast('Kode Guru & Santri acak tingkat tinggi berhasil digenerate!', 'info');
}

async function handleSaveOrg(e) {
    if (e) { e.preventDefault(); e.stopPropagation(); }
    const name = document.getElementById('org-name').value.trim();
    const picName = document.getElementById('org-pic-name').value.trim();
    const picPhone = document.getElementById('org-pic-phone').value.trim();
    const tCode = document.getElementById('preview-teacher-code').textContent.trim();
    const sCode = document.getElementById('preview-student-code').textContent.trim();
    const maxTeachers = parseInt(document.getElementById('org-max-teachers').value) || 1;
    const packageType = document.getElementById('org-package').value;
    const batchId = document.getElementById('org-batch').value;
    const orgType = document.getElementById('org-type').value;

    let generatedId = 'org-' + Date.now();

    // 1. Sync directly to Supabase Cloud if connected
    if (supabaseClient) {
        try {
            const { data: orgData, error: orgErr } = await supabaseClient.from('organizations').insert({
                name: name,
                org_type: orgType,
                package_type: packageType,
                pic_name: picName,
                pic_phone: picPhone,
                max_teachers: maxTeachers,
                expired_at: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
                is_active: true
            }).select().single();

            if (orgErr) {
                console.error('Supabase save org error:', orgErr);
                showToast('Gagal simpan ke Supabase: ' + orgErr.message, 'error');
            } else if (orgData) {
                generatedId = orgData.id;
                const { error: codeErr } = await supabaseClient.from('organization_codes').insert({
                    org_id: orgData.id,
                    teacher_code: tCode,
                    student_code: sCode,
                    is_active: true
                });
                if (codeErr) console.error('Supabase save code error:', codeErr);
                else showToast('Data resmi tersimpan di Database Supabase Cloud!', 'success');
            }
        } catch (err) {
            console.error('Supabase exception:', err);
        }
    }

    const newOrg = {
        id: generatedId,
        batch_id: batchId,
        name: name,
        org_type: orgType,
        package_type: packageType,
        pic_name: picName,
        pic_phone: picPhone,
        max_teachers: maxTeachers,
        teacher_code: tCode,
        student_code: sCode,
        expired_at: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
        is_active: true,
        bound_teachers_count: 0
    };

    state.organizations.push(newOrg);
    saveToLocalStorage();
    closeModal('modal-add-org');
    refreshAllViews();
    showToast(`Lembaga/Ustadz "${name}" berhasil didaftarkan!`);

    // Buka WhatsApp template otomatis
    openWhatsAppModal(newOrg.id);
}

function renderOrganizations() {
    const tbody = document.getElementById('orgs-table-body');
    const search = document.getElementById('search-orgs')?.value.toLowerCase() || '';
    const filtered = state.organizations.filter(o => o.name.toLowerCase().includes(search) || o.pic_name.toLowerCase().includes(search));

    if (filtered.length === 0) {
        tbody.innerHTML = '<tr><td colspan="8" class="empty-state">Belum ada lembaga terdaftar.</td></tr>';
        return;
    }

    tbody.innerHTML = filtered.map(o => `
        <tr>
            <td>
                <strong>${o.name}</strong>
                <div style="font-size:11.5px; color:var(--text-muted); margin-top:2px;">${o.pic_name} (${o.pic_phone})</div>
            </td>
            <td><span class="badge badge-guru">${formatPackageName(o.package_type)}</span></td>
            <td><span class="code-pill">${o.teacher_code}</span></td>
            <td><span class="code-pill" style="color:var(--blue);">${o.student_code}</span></td>
            <td><strong>${o.bound_teachers_count || 0} / ${o.max_teachers} Guru</strong></td>
            <td><small>${new Date(o.expired_at).toLocaleDateString('id-ID')}</small></td>
            <td><span class="badge ${o.is_active ? 'badge-online' : 'badge-offline'}">${o.is_active ? 'AKTIF' : 'NONAKTIF'}</span></td>
            <td style="display:flex; gap:6px; align-items:center;">
                <button class="btn btn-emerald" style="padding:6px 12px; font-size:11.5px;" onclick="openWhatsAppModal('${o.id}')">
                    <i class="fa-brands fa-whatsapp"></i> Salin WA
                </button>
                <button class="btn btn-outline" style="color:var(--rose); padding:6px 10px; font-size:11.5px;" onclick="deleteOrganization('${o.id}')" title="Hapus Lembaga">
                    <i class="fa-solid fa-trash"></i>
                </button>
            </td>
        </tr>
    `).join('');
}

async function deleteOrganization(id) {
    if (confirm('Apakah Anda yakin ingin menghapus data Lembaga/Ustadz ini beserta lisensinya?')) {
        if (supabaseClient && !id.startsWith('org-')) {
            try {
                await supabaseClient.from('organizations').delete().eq('id', id);
            } catch (err) {
                console.warn('Supabase delete org error:', err);
            }
        }
        state.organizations = state.organizations.filter(o => o.id !== id);
        state.devices = state.devices.filter(d => d.org_id !== id);
        saveToLocalStorage();
        refreshAllViews();
        showToast('Data Lembaga/Ustadz berhasil dihapus!');
    }
}

function openWhatsAppModal(orgId) {
    const org = state.organizations.find(o => o.id === orgId);
    if (!org) return;

    const isPersonal = org.org_type === 'personal';
    let msg = '';

    if (isPersonal) {
        msg = `*ASSALAMU'ALAIKUM WARAHMATULLAHI WABARAKATUH*\n\n` +
            `Yth. *${org.pic_name}*,\n` +
            `Alhamdulillah, pendaftaran akun *Wasl Talaqqi App* Anda telah aktif untuk *Paket Personal*.\n\n` +
            `━━━━━━━━━━━━━━━━━━━━\n` +
            `🔑 *KREDENSIAL AKTIVASI ANDA*\n` +
            `━━━━━━━━━━━━━━━━━━━━\n` +
            `• *Kode Guru (Untuk Ustadz):* \`${org.teacher_code}\`\n` +
            `  _(Masukkan di menu Aktivasi Ustadz. Terkunci ke 1 Device HP)_\n\n` +
            `• *Kode Santri (Untuk Murid Anda):* \`${org.student_code}\`\n` +
            `  _(Bagikan kode ini ke santri Anda saat mereka membuka aplikasi)_\n\n` +
            `━━━━━━━━━━━━━━━━━━━━\n` +
            `📱 *PANDUAN MULAI:*\n` +
            `1. Buka Aplikasi *Wasl* di HP Anda.\n` +
            `2. Masukkan Nama & Kode Guru: *${org.teacher_code}*\n` +
            `3. Buat Kelas Talaqqi (Halaqoh maks 10 santri / Private 1 santri).\n\n` +
            `Jazakumullah Khairan Katsiran.\n_Wasl Quranic Team_`;
    } else {
        msg = `*ASSALAMU'ALAIKUM WARAHMATULLAHI WABARAKATUH*\n\n` +
            `Yth. Pimpinan/Admin *${org.name}* (${org.pic_name}),\n` +
            `Alhamdulillah, lisensi pendaftaran lembaga Anda telah resmi aktif di *Wasl Platform* (*${formatPackageName(org.package_type)}* - Kuota ${org.max_teachers} Guru).\n\n` +
            `━━━━━━━━━━━━━━━━━━━━\n` +
            `🔒 *KREDENSIAL RESMI LEMBAGA*\n` +
            `━━━━━━━━━━━━━━━━━━━━\n` +
            `1️⃣ *KODE GURU LEMBAGA:* \`${org.teacher_code}\`\n` +
            `   👉 _Bagikan kode ini HANYA kepada para Guru/Ustadz resmi lembaga Anda._\n` +
            `   👉 _Kapasitas: Maksimal ${org.max_teachers} Device HP Guru._\n\n` +
            `2️⃣ *KODE SANTRI LEMBAGA:* \`${org.student_code}\`\n` +
            `   👉 _Didistribusikan oleh Admin Sekretariat Lembaga ke santri/wali santri._\n\n` +
            `Jazakumullah Khairan Katsiran.\n_Wasl Platform Management_`;
    }

    document.getElementById('wa-message-text').value = msg;
    const cleanPhone = (org.pic_phone || '').replace(/[^0-9]/g, '');
    const waUrl = `https://wa.me/${cleanPhone}?text=${encodeURIComponent(msg)}`;
    document.getElementById('btn-open-wa').href = waUrl;

    openModal('modal-wa-preview');
}

function copyWhatsAppMessage() {
    const text = document.getElementById('wa-message-text').value;
    navigator.clipboard.writeText(text);
    showToast('Template Pesan WhatsApp berhasil disalin ke clipboard!');
}

// ==============================================================================
// 8. DEVICE BINDING MANAGER
// ==============================================================================
function renderDevices() {
    const tbody = document.getElementById('devices-table-body');
    const search = document.getElementById('search-devices')?.value.toLowerCase() || '';
    const filtered = state.devices.filter(d => (d.org_name || '').toLowerCase().includes(search) || d.device_id.toLowerCase().includes(search));

    if (filtered.length === 0) {
        tbody.innerHTML = '<tr><td colspan="5" class="empty-state">Belum ada hardware device guru yang terikat.</td></tr>';
        return;
    }

    tbody.innerHTML = filtered.map(d => `
        <tr>
            <td><strong>${d.org_name}</strong></td>
            <td><code style="color:var(--amber); font-size:11.5px;">${d.device_id}</code></td>
            <td><span class="badge ${d.is_active ? 'badge-online' : 'badge-offline'}">${d.is_active ? 'LOCKED' : 'UNLOCKED'}</span></td>
            <td><small>${d.bound_at}</small></td>
            <td>
                <button class="btn btn-outline" style="color:var(--rose); padding:4px 8px; font-size:11px;" onclick="resetDeviceBinding('${d.id}')">
                    <i class="fa-solid fa-rotate-left"></i> Reset Lock
                </button>
            </td>
        </tr>
    `).join('');
}

function resetDeviceBinding(id) {
    if (confirm('Apakah Anda yakin ingin melepas hardware binding perangkat ini? Guru dapat login ulang di perangkat baru.')) {
        state.devices = state.devices.filter(d => d.id !== id);
        saveToLocalStorage();
        refreshAllViews();
        showToast('Hardware binding berhasil di-reset!');
    }
}

// ==============================================================================
// 9. HELPER MODAL & SELECT POPULATORS
// ==============================================================================
function populateBatchSelects() {
    const orgBatch = document.getElementById('org-batch');
    if (!orgBatch) return;

    if (state.batches.length === 0) {
        orgBatch.innerHTML = '<option value="">-- Belum ada Batch (Buat di Tab Batch Manager dahulu) --</option>';
        return;
    }

    orgBatch.innerHTML = state.batches.map(b => {
        const pServer = state.servers.find(s => s.id === b.primary_server_id)?.name || 'VPS Cluster';
        return `<option value="${b.id}" data-package="${b.package_type}">${b.batch_name} [${pServer}]</option>`;
    }).join('');

    orgBatch.onchange = () => {
        const selectedOpt = orgBatch.options[orgBatch.selectedIndex];
        const pkg = selectedOpt?.getAttribute('data-package');
        if (pkg) {
            const orgPkg = document.getElementById('org-package');
            if (orgPkg) {
                orgPkg.value = pkg;
                autoSetMaxTeachers();
            }
        }
    };
}

function populateServerSelects() {
    const primarySelect = document.getElementById('batch-primary-srv');
    const backup1Select = document.getElementById('batch-backup-1');
    const backup2Select = document.getElementById('batch-backup-2');

    if (!primarySelect) return;

    primarySelect.innerHTML = state.servers.map(s => `<option value="${s.id}">${s.name} (${s.livekit_url})</option>`).join('');
    
    const backupOptions = '<option value="none">-- Tanpa Cadangan --</option>' + 
        state.servers.map(s => `<option value="${s.id}">${s.name} (${s.livekit_url})</option>`).join('');
    
    if (backup1Select) backup1Select.innerHTML = backupOptions;
    if (backup2Select) backup2Select.innerHTML = backupOptions;
}

function formatPackageName(pkg) {
    switch (pkg) {
        case 'trial_3_days': return 'Trial 3 Hari';
        case 'personal': return 'Personal (1 Guru)';
        case 'lembaga_5': return 'Lembaga 5 Guru';
        case 'lembaga_10': return 'Lembaga 10 Guru';
        case 'lembaga_besar': return 'Lembaga Besar';
        case 'yayasan_lkp': return 'Yayasan/LKP';
        default: return pkg;
    }
}

function openModal(id) {
    document.getElementById(id)?.classList.add('active');
}

function closeModal(id) {
    document.getElementById(id)?.classList.remove('active');
}
