/// Shared client-side email validation.
///
/// The backend uses Pydantic's `EmailStr`, so this validator intentionally
/// avoids duplicating a different email grammar. It only gives fast, clear
/// feedback before a network call and supports ordinary local, academic and
/// organizational domains.
abstract final class EmailValidator {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static String? validate(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address';
    if (email.length > 254) return 'Email address is too long';
    if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address';
    return null;
  }
}