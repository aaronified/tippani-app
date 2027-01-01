import '../app_controller.dart';
import 'server_call.dart';

/// What the server's job [id] kept when it ended (`GET /jobs/{id}/result`); empty where its answer holds no result.
Future<Map<String, Object?>> jobResult(AppController controller, int id) async {
  final r = await serverCall(controller, (c) => c.getJson('/jobs/$id/result'));
  final inner = r is Map ? r['result'] : null;
  return inner is Map ? Map<String, Object?>.from(inner) : const {};
}
