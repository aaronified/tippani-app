import '../app_controller.dart';
import 'api_client.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';

/// Anything that went wrong asking the server for something, in words for the reader.
class ServerException implements Exception {
  const ServerException(
    this.message, {
    this.detail = '',
    this.status,
    this.failure,
  });

  /// What the reader is shown; a sentence of the server's that the app knows is in their language.
  final String message;

  /// The server's own words, where it sent any: kept apart from [message] so a screen can say a plain sentence and
  /// keep these behind it (the details of a ProblemNote) rather than print a server's raw string as the whole answer.
  final String detail;

  /// The HTTP status the server answered, where there was one (a 404 is "there is no such thing", not a failure).
  final int? status;

  /// How the call failed, where one was made: what to decide by, since [message] is in the reader's language.
  final ApiFailure? failure;

  /// Nothing came back: the server may still have done what was asked.
  bool get unanswered =>
      failure == ApiFailure.network || failure == ApiFailure.timeout;
  @override
  String toString() => message;
}

/// The sentence for a kind of failure, where the server said nothing of its own.
String failureWords(ApiFailure failure) => tx(switch (failure) {
  ApiFailure.network => 'app.admin_service.the_server_could_not_be_reached',
  ApiFailure.timeout => 'app.admin_service.the_server_took_too_long_to',
  ApiFailure.unauthorised =>
    'app.board_service.the_server_no_longer_accepts_this',
  ApiFailure.forbidden => 'app.account_service.the_server_does_not_allow_that',
  ApiFailure.rateLimited => 'app.board_service.the_server_asks_you_to_wait',
  ApiFailure.server ||
  ApiFailure.badResponse => 'app.admin_service.the_server_could_not_do_that',
});

/// A failed call in words for a service that raises its own exception: the server's own words as it sent them where it
/// sent any, else [otherwise], else the sentence for the kind of failure.
String failureSentence(ApiException e, {String? otherwise}) =>
    switch (e.failure) {
      ApiFailure.server || ApiFailure.badResponse =>
        e.detail.isNotEmpty ? e.detail : otherwise ?? failureWords(e.failure),
      _ => failureWords(e.failure),
    };

/// Runs [run] against the paired server and turns every way it can fail into a [ServerException] with a
/// plain message. A call that returns nothing (a delete) is fine: "not paired" is decided by [AppController.paired],
/// never by what [run] returns.
Future<T> serverCall<T>(
  AppController controller,
  Future<T> Function(ApiClient client) run,
) async {
  if (!controller.paired) {
    throw ServerException(tx('app.anthologies.not_paired'));
  }
  try {
    return await controller.withClient(run) as T;
  } on ApiException catch (e) {
    throw ServerException(
      switch (e.failure) {
        ApiFailure.server || ApiFailure.badResponse
            when e.detail.trim().isNotEmpty =>
          serverWords(e.detail.trim()),
        _ => failureWords(e.failure),
      },
      detail: e.detail.trim(),
      status: e.status,
      failure: e.failure,
    );
  }
}

Map<String, Object?> asMap(Object? v) => v is Map
    ? Map<String, Object?>.from(v)
    : throw ServerException(tx('app.server_call.unexpected'));
