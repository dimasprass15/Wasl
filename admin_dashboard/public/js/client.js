/**
 * WASL PLATFORM - CLIENT SIDE DASHBOARD CONTROLLER (Node.js + EJS API Engine)
 */

let appState = {
    servers: [],
    batches: [],
    organizations: [],
    devices: []
};

let currentTab = 'dashboard';

// Initialize on Load
document.addEventListener('DOMContentLoaded', () => {
    fetchData();
    autoGenerateCodes();

    // Prevent native form submission
    document.querySelectorAll('form').forEach(f => {
        f.addEventListener('submit', (e) => e.preventDefault());
    });
});

// Toast Notifications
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

// Mobile Sidebar
function toggleMobileSidebar() {
    const sidebar = document.getElementById('sidebar');
    const overlay = document.getElementById('sidebar-overlay');
    if (!sidebar || !overlay) return;

    sidebar.classList.toggle('open');
    overlay.classList.toggle('active');
}

// Modal Helpers
function openModal(id) {
    const modal = document.getElementById(id);
    if (!modal) return;

    if (id === 'modal-add-org') {
        populateBatchDropdown();
        autoSetMaxTeachers();
        autoGenerateCodes();
    } else if (id === 'modal-add-batch') {
        populateServerDropdowns();
    }

    modal.classList.add('active');
}

function closeModal(id) {
    const modal = document.getElementById(id);
    if (modal) modal.classList.remove('active');
}

// Modal backdrop click disabled: only close on explicit button click (X / Batal / Tutup)
function handleBackdropClick(event, id) {
    // Intentionally no-op to prevent accidental closing
}

// Navigation & Tab Switching
function switchTab(tabId) {
    currentTab = tabId;

    document.querySelectorAll('.nav-item').forEach(item => {
        item.classList.toggle('active', item.getAttribute('data-tab') === tabId);
    });

    document.querySelectorAll('.tab-content').forEach(section => {
        section.classList.toggle('active', section.id === `tab-${tabId}`);
    });

    // Update Header
    const titles = {
        dashboard: { title: 'Dashboard Ringkasan', subtitle: 'Pusat kendali multi-cluster VPS, lisensi lembaga, dan failover routing' },
        servers: { title: 'Cluster Server VPS & LiveKit', subtitle: 'Monitoring kapasitas dan konfigurasi node media server' },
        batches: { title: 'Batch Pendaftaran', subtitle: 'Pengelompokan pendaftaran eksklusif berbasis server pool' },
        organizations: { title: 'Manajemen Ustadz & Lembaga', subtitle: 'Penerbitan lisensi, masa aktif, dan kredensial dual-code' },
        devices: { title: 'Hardware Device Lock', subtitle: 'Manajemen binding perangkat fisik guru anti-tukar akun' },
        settings: { title: 'Pengaturan Koneksi Cloud', subtitle: 'Konfigurasi database Supabase & otorisasi server' }
    };

    if (titles[tabId]) {
        document.getElementById('page-title').innerText = titles[tabId].title;
        document.getElementById('page-subtitle').innerText = titles[tabId].subtitle;
    }

    // Close mobile drawer if open
    const sidebar = document.getElementById('sidebar');
    if (sidebar && sidebar.classList.contains('open')) {
        toggleMobileSidebar();
    }
}

// Fetch Full Data from Backend API
async function fetchData() {
    try {
        const [dataRes, statusRes] = await Promise.all([
            fetch('/api/data'),
            fetch('/api/status')
        ]);
        const json = await dataRes.json();
        const statusJson = await statusRes.json();

        if (statusJson.success) {
            const dot = document.getElementById('cloud-status-dot');
            const txt = document.getElementById('cloud-status-text');
            if (dot && txt) {
                if (statusJson.isConnected) {
                    dot.className = 'status-dot online';
                    txt.innerText = 'Supabase Connected';
                } else {
                    dot.className = 'status-dot offline';
                    txt.innerText = 'Local / Offline Mode';
                }
            }
        }

        if (json.success && json.state) {
            appState = json.state;
            renderAll();
        }
    } catch (e) {
        console.error('Error fetch data:', e);
    }
}

function renderAll() {
    renderStats();
    renderQuickLists();
    renderServersTable();
    renderBatchesTable();
    renderOrganizationsTable();
    renderDevicesTable();
}

function renderStats() {
    document.getElementById('stat-servers-count').innerText = appState.servers.length;
    document.getElementById('stat-orgs-count').innerText = appState.organizations.length;
    document.getElementById('stat-teachers-count').innerText = appState.devices.length;
    document.getElementById('stat-batches-count').innerText = appState.batches.length;
}

function renderQuickLists() {
    const quickServer = document.getElementById('quick-server-list');
    if (quickServer) {
        if (appState.servers.length === 0) {
            quickServer.innerHTML = `<div class="empty-state">Belum ada cluster server yang terdaftar.</div>`;
        } else {
            quickServer.innerHTML = appState.servers.map(srv => `
                <div style="display:flex; justify-content:space-between; align-items:center; padding:10px 0; border-bottom:1px solid var(--border-color);">
                    <div>
                        <div style="font-weight:700; font-size:13.5px;">${srv.name}</div>
                        <div style="font-size:11.5px; color:var(--text-muted);">${srv.livekit_url}</div>
                    </div>
                    <div>
                        <span class="badge ${srv.is_primary ? 'badge-primary' : 'badge-backup'}">
                            ${srv.is_primary ? 'Primary VPS' : 'Failover Pool'}
                        </span>
                    </div>
                </div>
            `).join('');
        }
    }

    const quickOrg = document.getElementById('quick-org-list');
    if (quickOrg) {
        if (appState.organizations.length === 0) {
            quickOrg.innerHTML = `<div class="empty-state">Belum ada pendaftaran lembaga.</div>`;
        } else {
            quickOrg.innerHTML = appState.organizations.slice(0, 5).map(org => `
                <div style="display:flex; justify-content:space-between; align-items:center; padding:10px 0; border-bottom:1px solid var(--border-color);">
                    <div>
                        <div style="font-weight:700; font-size:13.5px;">${org.name}</div>
                        <div style="font-size:11.5px; color:var(--text-muted);">PIC: ${org.pic_name} (${org.pic_phone})</div>
                    </div>
                    <div style="text-align:right;">
                        <span class="code-pill">${org.teacher_code || 'GURU-CODE'}</span>
                    </div>
                </div>
            `).join('');
        }
    }
}

// Server Modal Openers
function openAddServerModal() {
    document.getElementById('form-add-server').reset();
    document.getElementById('srv-id').value = '';
    document.getElementById('srv-status').value = 'online';
    document.getElementById('srv-capacity').value = 20;
    document.getElementById('modal-server-title').innerHTML = '<i class="fa-solid fa-server text-emerald"></i> Tambah Server VPS / LiveKit';
    openModal('modal-add-server');
}

function openEditServerModal(id) {
    const srv = appState.servers.find(s => s.id === id);
    if (!srv) return;

    document.getElementById('srv-id').value = srv.id;
    document.getElementById('srv-name').value = srv.name || '';
    document.getElementById('srv-url').value = srv.livekit_url || '';
    document.getElementById('srv-key').value = srv.livekit_api_key || '';
    document.getElementById('srv-secret').value = srv.livekit_api_secret || '';
    document.getElementById('srv-type').value = srv.is_primary ? 'primary' : 'backup';
    document.getElementById('srv-priority').value = srv.priority || 1;
    document.getElementById('srv-status').value = srv.status || 'online';
    document.getElementById('srv-capacity').value = srv.max_capacity || 20;

    document.getElementById('modal-server-title').innerHTML = '<i class="fa-solid fa-pen-to-square text-amber"></i> Edit Server VPS / LiveKit';
    openModal('modal-add-server');
}

async function handleToggleServerStatus(id) {
    try {
        const res = await fetch(`/api/servers/${id}/toggle-status`, { method: 'POST' });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, data.status === 'online' ? 'success' : 'info');
            await fetchData();
        } else {
            showToast(data.message || 'Gagal mengubah status server.', 'error');
        }
    } catch (e) {
        showToast('Error: ' + e.message, 'error');
    }
}

// Render Servers Grid
function renderServersTable() {
    const grid = document.getElementById('servers-grid');
    if (!grid) return;

    const filter = (document.getElementById('search-servers')?.value || '').toLowerCase();
    const filtered = appState.servers.filter(s => s.name.toLowerCase().includes(filter) || s.livekit_url.toLowerCase().includes(filter));

    if (filtered.length === 0) {
        grid.innerHTML = `<div class="empty-state" style="grid-column: 1 / -1;">Tidak ada cluster server yang cocok.</div>`;
        return;
    }

    grid.innerHTML = filtered.map(s => {
        const isOnline = s.status === 'online';
        const isMaint = s.status === 'maintenance';
        
        let statusText = 'Online';
        let statusClass = 'text-emerald';
        let badgeClass = 'badge-online';
        if (isMaint) {
            statusText = 'Maintenance';
            statusClass = 'text-amber';
            badgeClass = 'badge-maintenance';
        } else if (!isOnline) {
            statusText = 'Offline (Nonaktif)';
            statusClass = 'text-rose';
            badgeClass = 'badge-offline';
        }

        return `
            <div class="server-card">
                <div class="server-card-header">
                    <div class="server-title">
                        <h4>${s.name}</h4>
                        <p>${s.livekit_url}</p>
                    </div>
                    <div style="display:flex; flex-direction:column; align-items:flex-end; gap:4px;">
                        <span class="badge ${s.is_primary ? 'badge-primary' : 'badge-backup'}">
                            ${s.is_primary ? 'Primary' : `Priority ${s.priority || 2}`}
                        </span>
                        <span class="badge ${badgeClass}" style="font-size:10px;">${statusText}</span>
                    </div>
                </div>
                <div class="server-metrics">
                    <div class="metric-item">
                        <span>Status Jaringan</span>
                        <strong class="${statusClass}">
                            <i class="fa-solid fa-circle" style="font-size:8px;"></i> ${statusText}
                        </strong>
                    </div>
                    <div class="metric-item">
                        <span>Maksimal Kapasitas</span>
                        <strong>${s.max_capacity || 20} Kamar / VPS</strong>
                    </div>
                </div>
                <div class="server-actions" style="display:flex; gap:8px;">
                    <button class="btn btn-outline" style="flex:1; padding:8px 10px; font-size:12px;" onclick="openEditServerModal('${s.id}')">
                        <i class="fa-solid fa-pen-to-square text-amber"></i> Edit
                    </button>
                    ${isOnline ? `
                        <button class="btn btn-outline" style="flex:1; padding:8px 10px; font-size:12px; border-color:rgba(244,63,94,0.4); color:var(--rose);" onclick="handleToggleServerStatus('${s.id}')">
                            <i class="fa-solid fa-power-off"></i> Nonaktifkan
                        </button>
                    ` : `
                        <button class="btn btn-emerald" style="flex:1; padding:8px 10px; font-size:12px;" onclick="handleToggleServerStatus('${s.id}')">
                            <i class="fa-solid fa-bolt"></i> Aktifkan
                        </button>
                    `}
                    <button class="btn btn-outline" style="padding:8px 11px; font-size:12px; color:var(--rose);" onclick="handleDeleteServer('${s.id}')" title="Hapus Server">
                        <i class="fa-solid fa-trash"></i>
                    </button>
                </div>
            </div>
        `;
    }).join('');
}

// Render Batches Table
function renderBatchesTable() {
    const tbody = document.getElementById('batches-table-body');
    if (!tbody) return;

    const filter = (document.getElementById('search-batches')?.value || '').toLowerCase();
    const filtered = appState.batches.filter(b => b.batch_name.toLowerCase().includes(filter));

    if (filtered.length === 0) {
        tbody.innerHTML = `<tr><td colspan="6" class="empty-state">Tidak ada batch pendaftaran yang cocok.</td></tr>`;
        return;
    }

    const srvMap = {};
    appState.servers.forEach(s => { srvMap[s.id] = s.name; });

    tbody.innerHTML = filtered.map(b => `
        <tr>
            <td><strong>${b.batch_name}</strong></td>
            <td><span class="badge badge-primary">${b.package_type}</span></td>
            <td>${srvMap[b.primary_server_id] || 'VPS Primary Default'}</td>
            <td>${b.max_slots} Slot</td>
            <td><span class="badge badge-online">Terbuka</span></td>
            <td>
                <button class="btn btn-text" onclick="handleDeleteBatch('${b.id}')">
                    <i class="fa-solid fa-trash text-rose"></i>
                </button>
            </td>
        </tr>
    `).join('');
}

// Render Organizations Table
function renderOrganizationsTable() {
    const tbody = document.getElementById('orgs-table-body');
    if (!tbody) return;

    const filter = (document.getElementById('search-orgs')?.value || '').toLowerCase();
    const filtered = appState.organizations.filter(o =>
        o.name.toLowerCase().includes(filter) ||
        o.pic_name.toLowerCase().includes(filter) ||
        (o.teacher_code && o.teacher_code.toLowerCase().includes(filter)) ||
        (o.student_code && o.student_code.toLowerCase().includes(filter))
    );

    if (filtered.length === 0) {
        tbody.innerHTML = `<tr><td colspan="8" class="empty-state">Belum ada lembaga terdaftar yang cocok.</td></tr>`;
        return;
    }

    tbody.innerHTML = filtered.map(org => {
        const expDate = org.expired_at ? new Date(org.expired_at).toLocaleDateString('id-ID') : '30 Hari';
        const boundCount = org.bound_teachers_count || 0;
        const maxT = org.max_teachers || 1;

        return `
            <tr>
                <td>
                    <strong>${org.name}</strong><br>
                    <small style="color:var(--text-muted); font-size:11px;">PIC: ${org.pic_name} (${org.pic_phone})</small>
                </td>
                <td><span class="badge badge-primary">${org.package_type}</span></td>
                <td><span class="code-pill">${org.teacher_code || '-'}</span></td>
                <td><span class="code-pill" style="color:var(--blue);">${org.student_code || '-'}</span></td>
                <td>
                    <span class="badge ${boundCount >= maxT ? 'badge-maintenance' : 'badge-online'}">
                        ${boundCount} / ${maxT} Device
                    </span>
                </td>
                <td><small>${expDate}</small></td>
                <td><span class="badge badge-online">Aktif</span></td>
                <td>
                    <div style="display:flex; gap:6px;">
                        <button class="btn btn-emerald" style="padding:5px 9px; font-size:11.5px;" onclick="openWaModal('${org.id}')" title="Kirim WA">
                            <i class="fa-brands fa-whatsapp"></i> WA
                        </button>
                        <button class="btn btn-outline" style="padding:5px 9px; font-size:11.5px;" onclick="handleDeleteOrg('${org.id}')" title="Hapus">
                            <i class="fa-solid fa-trash text-rose"></i>
                        </button>
                    </div>
                </td>
            </tr>
        `;
    }).join('');
}

// Render Devices Table
function renderDevicesTable() {
    const tbody = document.getElementById('devices-table-body');
    if (!tbody) return;

    const filter = (document.getElementById('search-devices')?.value || '').toLowerCase();
    const filtered = appState.devices.filter(d =>
        d.device_id.toLowerCase().includes(filter) ||
        (d.org_name && d.org_name.toLowerCase().includes(filter))
    );

    if (filtered.length === 0) {
        tbody.innerHTML = `<tr><td colspan="5" class="empty-state">Belum ada hardware device guru yang terikat.</td></tr>`;
        return;
    }

    tbody.innerHTML = filtered.map(d => `
        <tr>
            <td><strong>${d.org_name || 'Lembaga Terdaftar'}</strong></td>
            <td><span class="code-pill">${d.device_id}</span></td>
            <td><span class="badge badge-maintenance"><i class="fa-solid fa-lock"></i> Locked</span></td>
            <td><small>${d.bound_at || 'Baru Saja'}</small></td>
            <td>
                <button class="btn btn-danger" style="padding:5px 10px; font-size:11.5px;" onclick="handleUnbindDevice('${d.device_id}', '${d.org_id}')">
                    <i class="fa-solid fa-unlock"></i> Reset / Unbind
                </button>
            </td>
        </tr>
    `).join('');
}

// Dual Random Code Generation
async function autoGenerateCodes() {
    const prefix = document.getElementById('code-prefix')?.value || '';
    const orgName = document.getElementById('org-name')?.value || '';
    
    let targetPrefix = prefix;
    if (!targetPrefix && orgName.trim().length > 0) {
        // extract acronym
        const words = orgName.trim().split(/\s+/);
        if (words.length >= 2) {
            targetPrefix = words.map(w => w[0]).join('').toUpperCase().substring(0, 5);
        } else {
            targetPrefix = words[0].substring(0, 4).toUpperCase();
        }
    }

    try {
        const res = await fetch('/api/generate-codes', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ prefix: targetPrefix })
        });
        const data = await res.json();
        if (data.success) {
            document.getElementById('preview-teacher-code').innerText = data.teacherCode;
            document.getElementById('preview-student-code').innerText = data.studentCode;
        }
    } catch (e) {
        console.error('Error generating codes:', e);
    }
}

function randomizeCode() {
    document.getElementById('code-prefix').value = '';
    autoGenerateCodes();
}

function autoSetMaxTeachers() {
    const pkg = document.getElementById('org-package')?.value;
    const input = document.getElementById('org-max-teachers');
    const noteMax = document.getElementById('preview-max-teachers');
    if (!input || !pkg) return;

    let val = 1;
    if (pkg === 'lembaga_5') val = 5;
    else if (pkg === 'lembaga_10') val = 10;
    else if (pkg === 'lembaga_besar') val = 20;
    else if (pkg === 'yayasan_lkp') val = 50;

    input.value = val;
    if (noteMax) noteMax.innerText = val;
}

function autoSetBatchSlots() {
    const pkg = document.getElementById('batch-package')?.value;
    const input = document.getElementById('batch-slots');
    if (!input || !pkg) return;

    if (pkg === 'personal' || pkg === 'trial_3_days') input.value = 20;
    else if (pkg === 'lembaga_5') input.value = 4;
    else if (pkg === 'lembaga_10') input.value = 2;
    else input.value = 1;
}

function populateBatchDropdown() {
    const select = document.getElementById('org-batch');
    if (!select) return;
    select.innerHTML = appState.batches.map(b => `<option value="${b.id}">${b.batch_name}</option>`).join('');
}

function populateServerDropdowns() {
    const srvSelect = document.getElementById('batch-primary-srv');
    if (!srvSelect) return;
    srvSelect.innerHTML = appState.servers.map(s => `<option value="${s.id}">${s.name} (${s.is_primary ? 'Primary' : 'Backup'})</option>`).join('');
}

// Form Handlers (Save / Delete)
async function handleSaveOrg(event) {
    if (event) event.preventDefault();

    const name = document.getElementById('org-name').value.trim();
    const pic_name = document.getElementById('org-pic-name').value.trim();
    const pic_phone = document.getElementById('org-pic-phone').value.trim();
    const org_type = document.getElementById('org-type').value;
    const package_type = document.getElementById('org-package').value;
    const batch_id = document.getElementById('org-batch').value;
    const max_teachers = document.getElementById('org-max-teachers').value;
    const duration = document.getElementById('org-duration').value;
    const teacher_code = document.getElementById('preview-teacher-code').innerText;
    const student_code = document.getElementById('preview-student-code').innerText;

    if (!name || !pic_name || !pic_phone) {
        showToast('Mohon lengkapi semua kolom wajib!', 'error');
        return;
    }

    try {
        const res = await fetch('/api/organizations', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                name,
                pic_name,
                pic_phone,
                org_type,
                package_type,
                batch_id,
                max_teachers,
                duration,
                teacher_code,
                student_code
            })
        });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            closeModal('modal-add-org');
            await fetchData();
            openWaModal(data.organization.id);
        } else {
            showToast(data.message || 'Gagal menyimpan organisasi.', 'error');
        }
    } catch (e) {
        showToast('Error koneksi backend: ' + e.message, 'error');
    }
}

async function handleDeleteOrg(id) {
    if (!confirm('Apakah Anda yakin ingin menghapus lembaga ini?')) return;
    try {
        const res = await fetch(`/api/organizations/${id}`, { method: 'DELETE' });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            await fetchData();
        }
    } catch (e) {
        showToast('Gagal menghapus: ' + e.message, 'error');
    }
}

async function handleSaveServer(event) {
    if (event) event.preventDefault();

    const id = document.getElementById('srv-id')?.value.trim() || undefined;
    const name = document.getElementById('srv-name').value.trim();
    const livekit_url = document.getElementById('srv-url').value.trim();
    const livekit_api_key = document.getElementById('srv-key').value.trim();
    const livekit_api_secret = document.getElementById('srv-secret').value.trim();
    const is_primary = document.getElementById('srv-type').value === 'primary';
    const priority = document.getElementById('srv-priority').value;
    const status = document.getElementById('srv-status')?.value || 'online';
    const max_capacity = document.getElementById('srv-capacity')?.value || 20;

    if (!name || !livekit_url) {
        showToast('Nama dan URL LiveKit wajib diisi!', 'error');
        return;
    }

    try {
        const res = await fetch('/api/servers', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
                id,
                name,
                livekit_url,
                livekit_api_key,
                livekit_api_secret,
                is_primary,
                priority,
                status,
                max_capacity
            })
        });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            closeModal('modal-add-server');
            await fetchData();
        }
    } catch (e) {
        showToast('Error: ' + e.message, 'error');
    }
}

async function handleDeleteServer(id) {
    if (!confirm('Hapus cluster server ini?')) return;
    try {
        const res = await fetch(`/api/servers/${id}`, { method: 'DELETE' });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            await fetchData();
        }
    } catch (e) {
        showToast('Gagal: ' + e.message, 'error');
    }
}

async function handleSaveBatch(event) {
    if (event) event.preventDefault();

    const batch_name = document.getElementById('batch-name').value.trim();
    const package_type = document.getElementById('batch-package').value;
    const primary_server_id = document.getElementById('batch-primary-srv').value;
    const max_slots = document.getElementById('batch-slots').value;

    if (!batch_name) {
        showToast('Nama batch wajib diisi!', 'error');
        return;
    }

    try {
        const res = await fetch('/api/batches', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ batch_name, package_type, primary_server_id, max_slots })
        });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            closeModal('modal-add-batch');
            await fetchData();
        }
    } catch (e) {
        showToast('Error: ' + e.message, 'error');
    }
}

async function handleDeleteBatch(id) {
    if (!confirm('Hapus batch pendaftaran ini?')) return;
    try {
        const res = await fetch(`/api/batches/${id}`, { method: 'DELETE' });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            await fetchData();
        }
    } catch (e) {
        showToast('Gagal: ' + e.message, 'error');
    }
}

async function handleUnbindDevice(deviceId, orgId) {
    if (!confirm(`Reset binding untuk hardware device ${deviceId}? Guru dapat mengaktifkan perangkat baru.`)) return;

    try {
        const res = await fetch('/api/devices/unbind', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ device_id: deviceId, org_id: orgId })
        });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            await fetchData();
        }
    } catch (e) {
        showToast('Gagal unbind: ' + e.message, 'error');
    }
}

// WhatsApp Template Generator
function openWaModal(orgId) {
    const org = appState.organizations.find(o => o.id === orgId);
    if (!org) return;

    const expDate = org.expired_at ? new Date(org.expired_at).toLocaleDateString('id-ID', { day: 'numeric', month: 'long', year: 'numeric' }) : '30 Hari';

    const msg = `*Assalamu'alaikum Warahmatullahi Wabarakatuh,*

Yth. *${org.pic_name}*
Pendaftaran Lisensi Platform *WASL* untuk *${org.name}* telah berhasil diaktifkan! 🎉

Berikut adalah rincian kredensial aktivasi resmi:
━━━━━━━━━━━━━━━━━━━━
📌 *Nama Lembaga / Akun:* ${org.name}
📦 *Paket Lisensi:* ${org.package_type.toUpperCase()} (Maks. ${org.max_teachers || 1} Guru)
⏳ *Masa Berlaku:* Hingga ${expDate}
━━━━━━━━━━━━━━━━━━━━

🔑 *KREDENSIAL AKTIVASI RESMI:*

👨‍🏫 *1. Master Kode Guru (Ustadz):*
\`${org.teacher_code}\`
*(Hanya untuk Ustadz / Guru pengajar. Terkunci ke maksimal ${org.max_teachers || 1} perangkat HP)*

📖 *2. Master Kode Santri:*
\`${org.student_code}\`
*(Dapat dibagikan kepada seluruh santri ${org.name} untuk masuk kelas talaqqi)*

━━━━━━━━━━━━━━━━━━━━
📲 *Panduan Memulai:*
1. Unduh aplikasi WASL di smartphone Anda.
2. Buka aplikasi dan pilih peran (*Guru / Santri*).
3. Masukkan Kode Aktivasi di atas dan nama tampilan Anda.
4. Anda langsung terhubung ke server talaqqi eksklusif!

Jika membutuhkan bantuan teknis, silakan hubungi tim Customer Support WASL.
Jazaakumullahu Khairan Katsiran.
━━━━━━━━━━━━━━━━━━━━
_Platform WASL - Exclusive Quranic Talaqqi Platform by Tahseena_`;

    document.getElementById('wa-message-text').value = msg;
    const cleanPhone = (org.pic_phone || '').replace(/[^0-9]/g, '');
    const waUrl = `https://wa.me/${cleanPhone}?text=${encodeURIComponent(msg)}`;
    document.getElementById('btn-open-wa').href = waUrl;

    openModal('modal-wa-preview');
}

function copyWhatsAppMessage() {
    const textarea = document.getElementById('wa-message-text');
    textarea.select();
    navigator.clipboard.writeText(textarea.value).then(() => {
        showToast('Pesan WhatsApp berhasil disalin ke clipboard!', 'success');
    }).catch(() => {
        showToast('Gagal menyalin pesan.', 'error');
    });
}

// Supabase Config & Cloud Sync
async function saveSupabaseConfig() {
    const url = document.getElementById('cfg-supabase-url').value.trim();
    const key = document.getElementById('cfg-supabase-key').value.trim();

    if (!url || !key) {
        showToast('Harap isi Supabase Project URL dan Service Role Key (secret)!', 'error');
        return;
    }

    showToast('Menghubungkan ke Supabase...', 'info');

    try {
        const res = await fetch('/api/config', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ url, key })
        });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            document.getElementById('cloud-status-dot').className = 'status-dot online';
            document.getElementById('cloud-status-text').innerText = 'Supabase Connected';
            await fetchData();
        } else {
            showToast(data.message, 'error');
        }
    } catch (e) {
        showToast('Koneksi backend gagal: ' + e.message, 'error');
    }
}

async function syncAllToCloud() {
    showToast('Menyinkronkan semua data ke Supabase Cloud...', 'info');
    try {
        const res = await fetch('/api/sync', { method: 'POST' });
        const data = await res.json();
        if (data.success) {
            showToast(data.message, 'success');
            await fetchData();
        } else {
            showToast(data.message || 'Sinkronisasi gagal.', 'error');
        }
    } catch (e) {
        showToast('Error sync: ' + e.message, 'error');
    }
}
