import 'package:flutter/foundation.dart';
import 'supabase_service.dart';

class ServerNode {
  final String id;
  final String name;
  final String livekitUrl;
  final String? livekitApiKey;
  final String? livekitApiSecret;
  final String? token;
  final int priority;
  final String status;

  ServerNode({
    required this.id,
    required this.name,
    required this.livekitUrl,
    this.livekitApiKey,
    this.livekitApiSecret,
    this.token,
    required this.priority,
    required this.status,
  });

  factory ServerNode.fromJson(Map<String, dynamic> json) {
    return ServerNode(
      id: json['id'] ?? '',
      name: json['name'] ?? 'VPS Server',
      livekitUrl: json['livekit_url'] ?? '',
      livekitApiKey: json['livekit_api_key'],
      livekitApiSecret: json['livekit_api_secret'],
      token: json['token'],
      priority: json['priority'] ?? 1,
      status: json['status'] ?? 'online',
    );
  }
}

class ServerRoutingService {
  /// Mendapatkan daftar server utama & cadangan untuk organisasi ini
  static Future<List<ServerNode>> getAvailableServers(String orgId) async {
    final List<ServerNode> servers = [];

    if (SupabaseService.isInitialized) {
      try {
        final res = await SupabaseService.client.rpc(
          'get_organization_servers_rpc',
          params: {'p_org_id': orgId},
        );

        if (res != null && res['success'] == true) {
          if (res['primary_server'] != null) {
            servers.add(ServerNode.fromJson(res['primary_server']));
          }
          if (res['backup_servers'] is List) {
            for (var b in res['backup_servers']) {
              servers.add(ServerNode.fromJson(b));
            }
          }
        }
      } catch (e) {
        debugPrint('[ServerRouting] RPC failed: $e');
      }
    }

    // Default Fallback Server jika belum ada server di database atau gagal RPC
    if (servers.isEmpty) {
      servers.add(ServerNode(
        id: 'default-primary',
        name: 'Wasl Cloud Singapore (Primary)',
        livekitUrl: 'wss://waslapp-q3ms9266.livekit.cloud',
        livekitApiKey: 'API3VTypiDxqVns',
        livekitApiSecret: 'yb4OICnsft1kYuV0N6ObUS49ffysY3U0fiLsb7KXKQIB',
        priority: 1,
        status: 'online',
      ));
    }

    return servers;
  }

  /// Memilih server terbaik (Auto-Failover Strategy)
  /// Menguji server secara berurutan: Primary -> Backup 1 -> Backup 2
  static Future<ServerNode> resolveActiveServer(String orgId) async {
    final servers = await getAvailableServers(orgId);

    for (final srv in servers) {
      if (srv.status != 'offline') {
        debugPrint('[ServerRouting] Menggunakan Server: ${srv.name} (${srv.livekitUrl}) Priority: ${srv.priority}');
        return srv;
      }
    }

    return servers.first;
  }
}
