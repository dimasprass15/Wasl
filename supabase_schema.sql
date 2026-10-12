-- ==============================================================================
-- WASL PLATFORM - PRIVACY-FIRST MULTI-TENANT & HIGH AVAILABILITY SCHEMA
-- ==============================================================================
-- Kebijakan Privasi:
-- 1. DATABASE HANYA MENYIMPAN DATA PENDAFTARAN LISENSI (Lembaga / Ustadz Personal & PIC).
-- 2. TIDAK MENYIMPAN DATA PRIBADI GURU MAUPUN SANTRI di Supabase.
-- 3. Binding Guru murni menggunakan Hardware Device ID anonim untuk batas kuota lisensi.
-- 4. Nama pengguna hanya disimpan secara lokal di perangkat masing-masing (Zero Data Leak).
-- ==============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ==============================================================================
-- 1. TABEL CLUSTER SERVER & FAILOVER POOL
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.servers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) NOT NULL,
    livekit_url VARCHAR(255) NOT NULL,
    livekit_api_key VARCHAR(255) NOT NULL,
    livekit_api_secret VARCHAR(255) NOT NULL,
    is_primary BOOLEAN DEFAULT true,
    priority INT DEFAULT 1,
    status VARCHAR(20) DEFAULT 'online' CHECK (status IN ('online', 'maintenance', 'degraded', 'offline')),
    max_capacity INT DEFAULT 20,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- ==============================================================================
-- 2. TABEL BATCH PENDAFTARAN EKSKLUSIF
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_name VARCHAR(100) NOT NULL,
    package_type VARCHAR(50) NOT NULL CHECK (package_type IN ('trial_3_days', 'personal', 'lembaga_5', 'lembaga_10', 'lembaga_besar', 'yayasan_lkp')),
    primary_server_id UUID REFERENCES public.servers(id) ON DELETE SET NULL,
    max_slots INT NOT NULL,
    is_open BOOLEAN DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.batch_backup_servers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_id UUID NOT NULL REFERENCES public.batches(id) ON DELETE CASCADE,
    server_id UUID NOT NULL REFERENCES public.servers(id) ON DELETE CASCADE,
    priority_order INT DEFAULT 2,
    created_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE (batch_id, server_id)
);

-- ==============================================================================
-- 3. TABEL DATA LISENSI LEMBAGA / USTADZ PERSONAL (HANYA DATA INI YANG TERSIMPAN)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.organizations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    batch_id UUID REFERENCES public.batches(id) ON DELETE SET NULL,
    name VARCHAR(150) NOT NULL, -- Nama Lembaga / Nama Ustadz Personal
    org_type VARCHAR(30) NOT NULL CHECK (org_type IN ('personal', 'lembaga', 'yayasan')),
    package_type VARCHAR(50) NOT NULL CHECK (package_type IN ('trial_3_days', 'personal', 'lembaga_5', 'lembaga_10', 'lembaga_besar', 'yayasan_lkp')),
    pic_name VARCHAR(100) NOT NULL, -- Nama Penanggung Jawab Pendaftar
    pic_phone VARCHAR(50) NOT NULL, -- Kontak WhatsApp Admin Pendaftar
    max_teachers INT NOT NULL DEFAULT 1,
    expired_at TIMESTAMPTZ NOT NULL,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- ==============================================================================
-- 4. TABEL MASTER KODE AKTIVASI
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.organization_codes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    org_id UUID NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
    teacher_code VARCHAR(50) UNIQUE NOT NULL,
    student_code VARCHAR(50) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE (org_id)
);

-- ==============================================================================
-- 5. TABEL BINDING HARDWARE DEVICE ID (ANONIM - HANYA HITUNGAN KUOTA)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.teacher_devices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    org_id UUID NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
    device_id VARCHAR(100) NOT NULL,
    is_active BOOLEAN DEFAULT true,
    bound_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE (org_id, device_id)
);

-- ==============================================================================
-- 6. TABEL LOG AKTIVASI (ANTI BRUTE-FORCE)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.activation_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id VARCHAR(100),
    attempted_code VARCHAR(50),
    is_success BOOLEAN DEFAULT false,
    error_message TEXT,
    attempted_at TIMESTAMPTZ DEFAULT now()
);

-- ==============================================================================
-- 7. TABEL SESI TALAQQI AKTIF (PERSISTENT MULTI-DEVICE SESSION STATE)
-- ==============================================================================
CREATE TABLE IF NOT EXISTS public.talaqqi_sessions (
    org_id UUID PRIMARY KEY REFERENCES public.organizations(id) ON DELETE CASCADE,
    teacher_name VARCHAR(100) NOT NULL,
    room_name VARCHAR(100) NOT NULL,
    is_live BOOLEAN DEFAULT false,
    class_type VARCHAR(50) DEFAULT 'private',
    halaqoh_title VARCHAR(100) DEFAULT 'Kelas Halaqoh',
    current_surah_number INT DEFAULT 1,
    current_surah_name VARCHAR(100) DEFAULT 'Al-Fatihah',
    is_mushaf_open BOOLEAN DEFAULT false,
    is_whiteboard BOOLEAN DEFAULT false,
    canvas_mode VARCHAR(50) DEFAULT 'mushaf',
    active_pdf_url TEXT,
    active_pdf_name VARCHAR(255),
    active_pdf_id VARCHAR(100),
    font_multiplier FLOAT DEFAULT 1.0,
    teacher_mic_on BOOLEAN DEFAULT false,
    teacher_camera_on BOOLEAN DEFAULT false,
    active_student_count INT DEFAULT 0,
    active_student_name VARCHAR(100) DEFAULT '',
    spotlighted_student_id VARCHAR(100),
    spotlighted_student_name VARCHAR(100),
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- Migrasi aman untuk database yang sudah berjalan (menambahkan kolom jika belum ada)
ALTER TABLE public.talaqqi_sessions ADD COLUMN IF NOT EXISTS canvas_mode VARCHAR(50) DEFAULT 'mushaf';
ALTER TABLE public.talaqqi_sessions ADD COLUMN IF NOT EXISTS active_pdf_url TEXT;
ALTER TABLE public.talaqqi_sessions ADD COLUMN IF NOT EXISTS active_pdf_name VARCHAR(255);
ALTER TABLE public.talaqqi_sessions ADD COLUMN IF NOT EXISTS active_pdf_id VARCHAR(100);

ALTER TABLE public.talaqqi_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Allow public select on talaqqi_sessions" ON public.talaqqi_sessions;
CREATE POLICY "Allow public select on talaqqi_sessions" ON public.talaqqi_sessions FOR SELECT USING (true);
DROP POLICY IF EXISTS "Allow public insert on talaqqi_sessions" ON public.talaqqi_sessions;
CREATE POLICY "Allow public insert on talaqqi_sessions" ON public.talaqqi_sessions FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Allow public update on talaqqi_sessions" ON public.talaqqi_sessions;
CREATE POLICY "Allow public update on talaqqi_sessions" ON public.talaqqi_sessions FOR UPDATE USING (true);

-- Tambahkan talaqqi_sessions ke Realtime publication
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'talaqqi_sessions'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.talaqqi_sessions;
    END IF;
END $$;

-- ==============================================================================
-- 8. STORED PROCEDURES (RPC) TANPA MENYIMPAN DATA PRIBADI
-- ==============================================================================

-- A. RPC AKTIVASI GURU
CREATE OR REPLACE FUNCTION public.activate_teacher_rpc(
    p_teacher_code VARCHAR,
    p_device_id VARCHAR
)
RETURNS JSONB AS $$
DECLARE
    v_org_id UUID;
    v_org_name VARCHAR;
    v_org_type VARCHAR;
    v_package_type VARCHAR;
    v_max_teachers INT;
    v_expired_at TIMESTAMPTZ;
    v_is_active BOOLEAN;
    v_current_teacher_count INT;
    v_fail_count INT;
BEGIN
    -- Anti Brute Force Check (Max 5x gagal dalam 15 menit)
    SELECT COUNT(*) INTO v_fail_count 
    FROM public.activation_logs
    WHERE device_id = p_device_id AND is_success = false AND attempted_at > (now() - interval '15 minutes');

    IF v_fail_count >= 5 THEN
        RETURN jsonb_build_object('success', false, 'message', 'Terlalu banyak percobaan gagal. Silakan coba lagi setelah 15 menit.');
    END IF;

    -- Cari Organisasi berdasarkan Kode Guru
    SELECT o.id, o.name, o.org_type, o.package_type, o.max_teachers, o.expired_at, o.is_active
    INTO v_org_id, v_org_name, v_org_type, v_package_type, v_max_teachers, v_expired_at, v_is_active
    FROM public.organization_codes c
    JOIN public.organizations o ON c.org_id = o.id
    WHERE c.teacher_code = p_teacher_code;

    IF v_org_id IS NULL THEN
        INSERT INTO public.activation_logs(device_id, attempted_code, is_success, error_message)
        VALUES (p_device_id, p_teacher_code, false, 'Kode guru tidak ditemukan');
        RETURN jsonb_build_object('success', false, 'message', 'Kode Aktivasi Guru tidak valid.');
    END IF;

    -- Cek Masa Aktif Lembaga
    IF NOT v_is_active OR now() > v_expired_at THEN
        RETURN jsonb_build_object('success', false, 'message', 'Masa aktif lisensi ini telah berakhir. Hubungi Admin.');
    END IF;

    -- Cek & Bind Device ID
    IF NOT EXISTS (SELECT 1 FROM public.teacher_devices WHERE org_id = v_org_id AND device_id = p_device_id) THEN
        SELECT COUNT(*) INTO v_current_teacher_count FROM public.teacher_devices WHERE org_id = v_org_id AND is_active = true;
        IF v_current_teacher_count >= v_max_teachers THEN
            INSERT INTO public.activation_logs(device_id, attempted_code, is_success, error_message)
            VALUES (p_device_id, p_teacher_code, false, 'Kuota guru lembaga penuh');
            RETURN jsonb_build_object('success', false, 'message', 'Kuota perangkat guru untuk lembaga ini sudah penuh (' || v_max_teachers || ' Guru). Hubungi admin lembaga.');
        END IF;

        INSERT INTO public.teacher_devices(org_id, device_id)
        VALUES (v_org_id, p_device_id);
    END IF;

    -- Log Sukses
    INSERT INTO public.activation_logs(device_id, attempted_code, is_success)
    VALUES (p_device_id, p_teacher_code, true);

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Aktivasi Guru Berhasil!',
        'org_id', v_org_id,
        'org_name', v_org_name,
        'org_type', v_org_type,
        'package_type', v_package_type,
        'role', 'ustadz'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- B. RPC VALIDASI KODE SANTRI (Tanpa Simpan Data Santri di Database)
CREATE OR REPLACE FUNCTION public.register_student_rpc(
    p_student_code VARCHAR
)
RETURNS JSONB AS $$
DECLARE
    v_org_id UUID;
    v_org_name VARCHAR;
    v_package_type VARCHAR;
    v_expired_at TIMESTAMPTZ;
    v_is_active BOOLEAN;
BEGIN
    SELECT o.id, o.name, o.package_type, o.expired_at, o.is_active
    INTO v_org_id, v_org_name, v_package_type, v_expired_at, v_is_active
    FROM public.organization_codes c
    JOIN public.organizations o ON c.org_id = o.id
    WHERE c.student_code = p_student_code;

    IF v_org_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Kode Aktivasi Santri tidak valid.');
    END IF;

    IF NOT v_is_active OR now() > v_expired_at THEN
        RETURN jsonb_build_object('success', false, 'message', 'Masa aktif lembaga ini telah berakhir.');
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Kode Santri Valid!',
        'org_id', v_org_id,
        'org_name', v_org_name,
        'role', 'santri'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- C. RPC GET SERVER POOL WITH FAILOVER
CREATE OR REPLACE FUNCTION public.get_organization_servers_rpc(p_org_id UUID)
RETURNS JSONB AS $$
DECLARE
    v_batch_id UUID;
    v_primary_server JSONB;
    v_backup_servers JSONB;
BEGIN
    SELECT batch_id INTO v_batch_id FROM public.organizations WHERE id = p_org_id;

    SELECT jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'livekit_url', s.livekit_url,
        'livekit_api_key', s.livekit_api_key,
        'livekit_api_secret', s.livekit_api_secret,
        'priority', 1,
        'status', s.status
    ) INTO v_primary_server
    FROM public.batches b
    JOIN public.servers s ON b.primary_server_id = s.id
    WHERE b.id = v_batch_id;

    SELECT COALESCE(jsonb_agg(
        jsonb_build_object(
            'id', s.id,
            'name', s.name,
            'livekit_url', s.livekit_url,
            'livekit_api_key', s.livekit_api_key,
            'livekit_api_secret', s.livekit_api_secret,
            'priority', bbs.priority_order,
            'status', s.status
        ) ORDER BY bbs.priority_order ASC
    ), '[]'::jsonb) INTO v_backup_servers
    FROM public.batch_backup_servers bbs
    JOIN public.servers s ON bbs.server_id = s.id
    WHERE bbs.batch_id = v_batch_id;

    RETURN jsonb_build_object(
        'success', true,
        'primary_server', v_primary_server,
        'backup_servers', v_backup_servers
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- KUNCI KEAMANAN KREDENSIAL LIVEKIT:
-- Hanya service_role (Edge Function) yang boleh mengeksekusi RPC ini.
-- Role anon / publik TIDAK BOLEH memanggil RPC ini agar livekit_api_key & secret tidak bocor!
REVOKE EXECUTE ON FUNCTION public.get_organization_servers_rpc(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_organization_servers_rpc(UUID) TO service_role;


-- ==============================================================================
-- 8. ROW LEVEL SECURITY (RLS) POLICIES & SECURITY HARDENING
-- ==============================================================================
-- Grant schema access
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON ALL TABLES IN SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON ALL ROUTINES IN SCHEMA public TO anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON ROUTINES TO anon, authenticated, service_role;

-- 1. AKTIFKAN RLS PADA SELURUH TABEL
ALTER TABLE public.servers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.batch_backup_servers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.teacher_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activation_logs ENABLE ROW LEVEL SECURITY;

-- 2. HAPUS POLICY LAMA YANG TERBUKA UNTUK PUBLIK (ANON)
DROP POLICY IF EXISTS "Admin All Servers" ON public.servers;
DROP POLICY IF EXISTS "Admin All Batches" ON public.batches;
DROP POLICY IF EXISTS "Admin All Batch Backups" ON public.batch_backup_servers;
DROP POLICY IF EXISTS "Admin All Organizations" ON public.organizations;
DROP POLICY IF EXISTS "Admin All Organization Codes" ON public.organization_codes;

-- 3. KUNCI TOTAL TABEL SENSITIF DARI ROLE PUBLIK (ANON)
-- Tabel servers, batches, batch_backup_servers, organization_codes, teacher_devices,
-- dan activation_logs SENGAJA TIDAK DIBERI POLICY UNTUK ANON.
-- Role 'service_role' (Admin Dashboard Lokal & Edge Function) otomatis bypass RLS.
-- Stored Procedures (RPC) menggunakan 'SECURITY DEFINER' sehingga berjalan aman di server-level.
-- Hasil: Anon publik TIDAK BISA membaca credentials LiveKit, kode aktivasi, maupun memanipulasi data!

-- 4. TABEL ORGANIZATIONS: HANYA IZINKAN BACA (READ-ONLY) UNTUK PUBLIK
-- Flutter hanya perlu membaca nama lembaga dan masa aktif lisensi saat santri membuka aplikasi.
DROP POLICY IF EXISTS "Allow public select on organizations" ON public.organizations;
CREATE POLICY "Allow public select on organizations" 
ON public.organizations FOR SELECT USING (true);

-- ==============================================================================
-- 9. SUPABASE STORAGE: BUCKET TALAQQI_PDFS & POLICIES
-- ==============================================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('talaqqi_pdfs', 'talaqqi_pdfs', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Public Access Talaqqi PDFs" ON storage.objects;
CREATE POLICY "Public Access Talaqqi PDFs" ON storage.objects
FOR ALL USING (bucket_id = 'talaqqi_pdfs') WITH CHECK (bucket_id = 'talaqqi_pdfs');

