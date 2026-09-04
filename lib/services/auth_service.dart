import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Stream of user changes (for real-time auth state)
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Sign up with email and password
  Future<UserCredential?> signUp({
    required String email,
    required String password,
    required String username,
    required String phone,
    required String address,
  }) async {
    // Check if account already exists with this email or phone
    final existingAccount = await checkForExistingAccount(
      email: email,
      phone: phone,
    );
    
    if (existingAccount != null) {
      throw FirebaseAuthException(
        code: 'account-already-exists',
        message: 'An account already exists with this email or phone number. Please sign in instead.',
      );
    }
    
    // Create user in Firebase Auth
    UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    User? user = userCredential.user;

    if (user != null) {
      // Update display name
      await user.updateDisplayName(username);

      // Save user profile to Firestore
      await _firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'username': username,
        'email': email,
        'phone': phone,
        'address': address,
        'karma_score': 3.0,
        'times_helped': 0,
        'times_asked': 0,
        'profile_image': '',
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });
    }

    return userCredential;
  }

  /// Sign in with email and password
  Future<UserCredential?> signIn({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
  }

  /// Sign out
  Future<void> signOut() async {
    return await _auth.signOut();
  }

  /// Phone auth â€“ step 1: send OTP
  Future<void> verifyPhone({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(FirebaseAuthException e) onFailed,
    required void Function(PhoneAuthCredential credential) onAutoVerified,
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      verificationCompleted: onAutoVerified,
      verificationFailed: onFailed,
      codeSent: (String verificationId, int? resendToken) {
        onCodeSent(verificationId);
      },
      codeAutoRetrievalTimeout: (_) {},
      timeout: const Duration(seconds: 60),
    );
  }

  /// Phone auth â€“ step 2: sign in with OTP
  Future<UserCredential> signInWithOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    final userCredential = await _auth.signInWithCredential(credential);
    
    // Check for existing account with this phone and link it
    if (userCredential.user != null) {
      await _linkExistingAccountByPhone(userCredential.user!);
    }
    
    return userCredential;
  }

  /// Normalize phone number - keep only digits with country code
  String _normalizePhoneNumber(String phone) {
    // Remove all non-digit characters except leading +
    return phone.replaceAll(RegExp(r'[^\d+]'), '');
  }

  /// Link existing account by phone number or create new profile
  Future<void> _linkExistingAccountByPhone(User user) async {
    final phoneNumber = user.phoneNumber;
    final email = user.email;
    
    if ((phoneNumber == null || phoneNumber.isEmpty) && 
        (email == null || email.isEmpty)) {
      return;
    }
    
    try {
      Map<String, dynamic>? existingData;
      String? existingDocId;
      
      // Normalize phone for comparison
      final normalizedPhone = phoneNumber != null ? _normalizePhoneNumber(phoneNumber) : '';
      
      // Try to find account by phone number first
      if (normalizedPhone.isNotEmpty) {
        // Get all users and find by normalized phone (Firestore doesn't support regex in queries)
        final allUsersSnapshot = await _firestore.collection('users').get();
        
        for (final doc in allUsersSnapshot.docs) {
          final storedPhone = doc['phone'] ?? '';
          final normalizedStored = _normalizePhoneNumber(storedPhone);
          
          if (normalizedStored == normalizedPhone && normalizedPhone.isNotEmpty) {
            existingData = doc.data();
            existingDocId = doc.id;
            print('Found existing account by phone: $existingDocId');
            break;
          }
        }
      }
      
      // If not found by phone, try to find by email
      if (existingData == null && email != null && email.isNotEmpty) {
        final emailQuery = await _firestore
            .collection('users')
            .where('email', isEqualTo: email)
            .limit(1)
            .get();
        
        if (emailQuery.docs.isNotEmpty) {
          existingData = emailQuery.docs.first.data();
          existingDocId = emailQuery.docs.first.id;
          print('Found existing account by email: $existingDocId');
        }
      }
      
      if (existingData != null && existingDocId != null) {
        // Account exists! Update it with new UID and phone
        print('Linking existing account $existingDocId to new UID ${user.uid}');
        await _firestore.collection('users').doc(user.uid).set({
          ...existingData,
          'uid': user.uid,  // Update UID to new auth user
          'phone': phoneNumber ?? existingData['phone'] ?? '',
          'email': email ?? existingData['email'] ?? '',
          'updated_at': FieldValue.serverTimestamp(),
        });
        
        // Delete old document if different UID
        if (existingDocId != user.uid) {
          print('Deleting old document: $existingDocId');
          await _firestore.collection('users').doc(existingDocId).delete();
        }
      } else {
        // No existing account, create new profile
        print('No existing account found, creating new profile for UID: ${user.uid}');
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'username': user.displayName ?? 'User',
          'email': email ?? '',
          'phone': phoneNumber ?? '',
          'address': '',
          'karma_score': 3.0,
          'times_helped': 0,
          'times_asked': 0,
          'profile_image': '',
          'created_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      print('Error linking account by phone: $e');
      // Fallback: create new profile
      final userDoc = _firestore.collection('users').doc(user.uid);
      final snapshot = await userDoc.get();
      if (!snapshot.exists) {
        await userDoc.set({
          'uid': user.uid,
          'username': user.displayName ?? 'User',
          'email': user.email ?? '',
          'phone': phoneNumber ?? '',
          'address': '',
          'karma_score': 3.0,
          'times_helped': 0,
          'times_asked': 0,
          'profile_image': '',
          'created_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }
  }

  /// Link phone number to existing email account
  Future<void> linkPhoneToAccount({
    required String phoneNumber,
    required PhoneAuthCredential credential,
  }) async {
    if (_auth.currentUser == null) throw Exception('No user logged in');
    
    // Link phone credential to current user
    await _auth.currentUser!.linkWithCredential(credential);
    
    // Update phone number in Firestore
    await _firestore.collection('users').doc(_auth.currentUser!.uid).update({
      'phone': phoneNumber,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  /// Get user profile from Firestore
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();
    return doc.data();
  }

  /// Update user profile
  Future<void> updateUserProfile({
    required String uid,
    required String username,
    required String phone,
    required String address,
  }) async {
    await _firestore.collection('users').doc(uid).update({
      'username': username,
      'phone': phone,
      'address': address,
      'updated_at': FieldValue.serverTimestamp(),
    });

    // Also update Firebase Auth display name
    await currentUser?.updateDisplayName(username);
  }

  /// Check if email is valid Pondiuni email
  bool isValidPondiuniEmail(String email) {
    return email.endsWith('@pondiuni.ac.in');
  }

  /// Check if account exists by email or phone and merge if found
  Future<Map<String, dynamic>?> checkForExistingAccount({
    String? email,
    String? phone,
  }) async {
    try {
      if (email != null && email.isNotEmpty) {
        final emailQuery = await _firestore
            .collection('users')
            .where('email', isEqualTo: email)
            .limit(1)
            .get();
        if (emailQuery.docs.isNotEmpty) {
          return emailQuery.docs.first.data();
        }
      }
      
      if (phone != null && phone.isNotEmpty) {
        final phoneQuery = await _firestore
            .collection('users')
            .where('phone', isEqualTo: phone)
            .limit(1)
            .get();
        if (phoneQuery.docs.isNotEmpty) {
          return phoneQuery.docs.first.data();
        }
      }
      
      return null;
    } catch (e) {
      print('Error checking existing account: $e');
      return null;
    }
  }

  /// Get error message from FirebaseAuthException
  String getErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return 'The password provided is too weak.';
      case 'email-already-in-use':
        return 'An account already exists for that email.';
      case 'account-already-exists':
        return e.message ?? 'An account already exists with this email or phone. Please sign in instead.';
      case 'invalid-email':
        return 'The email address is badly formatted.';
      case 'user-not-found':
        return 'No user found for that email.';
      case 'wrong-password':
        return 'Wrong password provided.';
      case 'user-disabled':
        return 'This user account has been disabled.';
      case 'operation-not-allowed':
        return 'Email/password accounts are not enabled.';
      case 'invalid-verification-code':
        return 'The OTP entered is invalid.';
      case 'session-expired':
        return 'The OTP session has expired. Please resend.';
      default:
        return e.message ?? 'An error occurred. Please try again.';
    }
  }
}

