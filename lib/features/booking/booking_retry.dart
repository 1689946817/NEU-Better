/// Only the read-only availability page can retry. Never retry a POST whose
/// result may already have taken effect on the school's server.
Duration? bookingRetryDelay(
  int completedChecks, {
  bool validationStarted = false,
  Duration elapsed = Duration.zero,
}) {
  if (validationStarted ||
      completedChecks >= 20 ||
      elapsed >= const Duration(minutes: 2)) {
    return null;
  }
  return Duration(
    seconds: completedChecks <= 1
        ? 3
        : completedChecks == 2
        ? 5
        : 10,
  );
}
