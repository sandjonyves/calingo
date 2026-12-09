import '../../../core/network/api_client.dart';
import '../../../core/network/api_json.dart';
import '../domain/conversation.dart';
import '../domain/conversation_repository.dart';

/// Conversations via l'API REST du backend (docs/API_CONTRACT.md §2).
class ApiConversationRepository implements ConversationRepository {
  ApiConversationRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<Conversation>> list() async {
    final data = await _api.getList('/conversations');
    final list = [
      for (final c in data) ApiJson.conversation(c as Map<String, dynamic>),
    ]..sort((a, b) => b.lastActivity.compareTo(a.lastActivity));
    return list;
  }

  @override
  Future<Conversation> create() async =>
      ApiJson.conversation(await _api.post('/conversations'));

  @override
  Future<Conversation> join(String inviteCode) async => ApiJson.conversation(
    await _api.post(
      '/conversations/join',
      body: {'code': inviteCode.trim().toUpperCase()},
    ),
  );

  @override
  Future<Conversation> get(String id) async =>
      ApiJson.conversation(await _api.get('/conversations/$id'));

  @override
  Future<Conversation> close(String id) async =>
      ApiJson.conversation(await _api.post('/conversations/$id/close'));
}
