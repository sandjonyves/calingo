import '../../../core/mock/mock_backend.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/conversation.dart';
import '../domain/conversation_repository.dart';

/// Conversations simulées.
///
/// Codes d'invitation de démonstration :
/// - `DEMOBA` : un locuteur bamoun attend un locuteur ewondo ;
/// - `DEMOEW` : un locuteur ewondo attend un locuteur bamoun ;
/// - `PLEIN1` : conversation déjà complète (CA02).
class MockConversationRepository implements ConversationRepository {
  MockConversationRepository(this._backend, this._auth);

  final MockBackend _backend;
  final AuthRepository _auth;

  @override
  Future<List<Conversation>> list() async {
    await _latency();
    return _backend.conversationsOf(_auth.requireUserId());
  }

  @override
  Future<Conversation> create() async {
    await _latency();
    return _backend.createConversation(_auth.requireUserId());
  }

  @override
  Future<Conversation> join(String inviteCode) async {
    await _latency();
    return _backend.joinConversation(_auth.requireUserId(), inviteCode);
  }

  @override
  Future<Conversation> get(String id) async {
    await _latency();
    return _backend.conversation(_auth.requireUserId(), id);
  }

  @override
  Future<Conversation> close(String id) async {
    await _latency();
    return _backend.closeConversation(_auth.requireUserId(), id);
  }

  Future<void> _latency() => Future<void>.delayed(
    Duration(milliseconds: (300 * _backend.latency).round()),
  );
}
