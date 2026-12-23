import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Whether Firebase initialized successfully this run. Phone-OTP login is
/// only offered when this is true -- see mobile/README.md "Setting up
/// phone login (Firebase)" for what makes it initialize for real (a
/// google-services.json from your own Firebase project). Without one,
/// this just silently stays false so the rest of the app (email+password)
/// keeps working.
bool firebaseReady = false;

Future<void> initFirebase() async {
  try {
    await Firebase.initializeApp();
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }
}

class PhoneAuthException implements Exception {
  final String message;
  PhoneAuthException(this.message);

  @override
  String toString() => message;
}

/// Thin wrapper around FirebaseAuth's phone-OTP flow (send code, verify
/// code, return the Firebase ID token the backend verifies server-side --
/// see App\Core\FirebaseAuth and Api\AuthController::phoneVerify). Callers
/// only see two steps: sendCode() then verifyCode().
class PhoneAuthFlow {
  String? _verificationId;

  Future<void> sendCode(String phoneNumber) {
    final completer = Completer<void>();
    FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (_) {
        // Auto-verified by Play services on some Android devices without
        // the user ever seeing a code -- we still require them to press
        // Verify, so there's nothing to do here.
      },
      verificationFailed: (e) {
        if (!completer.isCompleted) {
          completer.completeError(PhoneAuthException(e.message ?? 'Could not send the verification code.'));
        }
      },
      codeSent: (verificationId, _) {
        _verificationId = verificationId;
        if (!completer.isCompleted) completer.complete();
      },
      codeAutoRetrievalTimeout: (verificationId) {
        _verificationId = verificationId;
      },
    );
    return completer.future;
  }

  Future<String> verifyCode(String smsCode) async {
    final verificationId = _verificationId;
    if (verificationId == null) {
      throw PhoneAuthException('Please request a code first.');
    }
    try {
      final credential = PhoneAuthProvider.credential(verificationId: verificationId, smsCode: smsCode);
      final userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCredential.user?.getIdToken();
      if (idToken == null) throw PhoneAuthException('Verification failed. Please try again.');
      return idToken;
    } on FirebaseAuthException catch (e) {
      throw PhoneAuthException(e.message ?? 'That code was incorrect or has expired.');
    }
  }
}
