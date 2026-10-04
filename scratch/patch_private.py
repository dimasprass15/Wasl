import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\private_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# Make sure Supabase import exists (for Edge Function invoke)
if "import 'package:supabase_flutter/supabase_flutter.dart';" not in content:
    content = "import 'package:supabase_flutter/supabase_flutter.dart';\n" + content

# Replace the monolithic try-block inside _initLiveKitSFU
start_marker = "    try {\n      final session = await SupabaseService.getLocalUserSession();"
end_marker = "      _livekitRoom = room;"

start_idx = content.find(start_marker)
end_idx = content.find(end_marker)

if start_idx != -1 and end_idx != -1:
    new_logic = '''    try {
      final session = await SupabaseService.getLocalUserSession();
      String effectiveOrgId = (widget.orgId != null && widget.orgId!.trim().isNotEmpty)
          ? widget.orgId!.trim()
          : (session['orgId'] ?? '');

      if (effectiveOrgId.isEmpty || effectiveOrgId == 'default_org') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error: ID Lembaga tidak valid.')),
          );
          Navigator.of(context).pop();
        }
        return;
      }

      // --- ORKESTRASI VIA SUPABASE EDGE FUNCTION ---
      final response = await Supabase.instance.client.functions.invoke(
        'talaqqi_orchestrator',
        body: {
          'action': widget.isGuru ? 'start_class' : 'join_class',
          'orgId': effectiveOrgId,
          'guruName': widget.guruName,
          'santriName': widget.santriName,
          'classType': widget.classType,
          'halaqohTitle': widget.halaqohTitle ?? (widget.classType == 'halaqoh' ? 'Kelas Halaqoh' : 'Kelas Private'),
        },
      );

      final data = response.data;
      if (data == null || data['token'] == null) {
        throw Exception(data?['error'] ?? 'Gagal mendapatkan akses kelas.');
      }

      final token = data['token'];
      _effectiveRoomName = data['roomName'];
      
      final livekitUrl = data['livekitUrl'] ?? const String.fromEnvironment('LIVEKIT_URL', defaultValue: 'wss://wasl-tahseena-i0s7ndch.livekit.cloud');
      
      final room = await LivekitService.connectToRoom(
        livekitUrl: livekitUrl,
        token: token,
      );

      final identity = widget.isGuru 
          ? 'guru_${widget.guruName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}' 
          : 'santri_${widget.santriName.toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';

      if (!mounted) {
        await releaseClaimedPrivateSeatIfSelf();
        await room.disconnect();
        await room.dispose();
        return;
      }

      // Private 1-on-1 Gating Check: Hanya 1 santri yang diperbolehkan di dalam kelas private
      if (widget.classType == 'private' && !widget.isGuru) {
        final existingSantri = room.remoteParticipants.values.where((p) {
          final isSantri = p.identity.startsWith('santri') && p.identity != identity;
          if (!isSantri) return false;
          final pClean = p.name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final myClean = widget.santriName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final isSame = pClean.isNotEmpty && pClean == myClean;
          return !isSame;
        }).toList();

        if (existingSantri.isNotEmpty) {
          final occName = existingSantri.first.name.isNotEmpty ? existingSantri.first.name : 'santri lain';
          debugPrint('[Wasl Private Gating] Room is occupied by: $occName. Rejecting second student.');
          claimedPrivateSeat = false;
          unawaited(
            SupabaseService.updateSessionOccupied(
              orgId: effectiveOrgId,
              isOccupied: true,
              studentName: occName,
            ).timeout(const Duration(seconds: 4), onTimeout: () {}),
          );
          await room.disconnect();
          await room.dispose();
          if (mounted) {
            _showPrivateRoomOccupiedDialog(occName);
          }
          return;
        }

        // Daftarkan presence Santri di WebSocket agar murid lain langsung tahu ruang terisi (<20ms)
        SupabaseService.trackStudentPresence(
          orgId: effectiveOrgId,
          studentName: widget.santriName,
        );
      }

      _livekitRoom = room;'''

    content = content[:start_idx] + new_logic + content[end_idx + len(end_marker):]

    with open(file_path, 'w', encoding='utf-8') as f:
        f.write(content)
    print("Patched private_talaqqi_screen.dart!")
else:
    print("Could not find markers.")
