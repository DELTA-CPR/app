/// Validates the code length accepted by JoinSessionRequest.
String? validateSessionCode(String? value) {
  final code = value?.trim() ?? '';
  if (code.isEmpty) return 'Enter a lobby code.';
  if (code.length < 4 || code.length > 16) {
    return 'Lobby codes must contain 4 to 16 characters.';
  }
  return null;
}

/// Accepts the nonnegative Int32 marker range used by device-link.
String? validateMarkerId(String? value) {
  final text = value?.trim() ?? '';
  final marker = int.tryParse(text);
  if (!RegExp(r'^\d+$').hasMatch(text) ||
      marker == null ||
      marker > 2147483647) {
    return 'Enter a whole marker ID from 0 to 2147483647.';
  }
  return null;
}

/// Matches the backend's trimmed nickname length constraint.
String? validateNickname(String? value) {
  final name = value?.trim() ?? '';
  return name.isEmpty || name.length > 32
      ? 'Enter a nickname of 1 to 32 characters.'
      : null;
}
