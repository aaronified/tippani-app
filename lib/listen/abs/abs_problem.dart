import 'abs_client.dart';

/// The token of the sentence that says what went wrong with an Audiobookshelf call. Pure, so the words are
/// tested. A call here went through the Tippani server, so "unauthorised" means the server's connection to
/// Audiobookshelf needs attention, not a login on this phone.
String absProblemToken(Object error) {
  if (error is AbsException) {
    return switch (error.failure) {
      AbsFailure.network => 'app.listen.unreachable',
      AbsFailure.timeout => 'app.listen.timeout',
      AbsFailure.unauthorised => 'app.listen.sign_in_again',
      AbsFailure.forbidden => 'app.listen.server_failed',
      AbsFailure.rateLimited => 'app.listen.rate_limited',
      AbsFailure.badResponse => 'app.listen.not_abs',
      AbsFailure.notFound => 'app.listen.not_abs',
      AbsFailure.server => 'app.listen.server_failed',
    };
  }
  return 'app.listen.sign_in_failed';
}
