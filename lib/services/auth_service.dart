import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // 현재 사용자 가져오기
  User? get currentUser => _auth.currentUser;

  // 인증 상태 스트림
  Stream<User?> get authStateChanges => _auth.authStateChanges();
  
  // 사용자 변경 스트림 (더 자주 업데이트됨)
  Stream<User?> get userChanges => _auth.userChanges();

  // Firestore에 사용자 정보 저장/업데이트
  Future<void> _saveUserToFirestore(User user) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        'uid': user.uid,
        'email': user.email ?? '',
        'displayName': user.displayName ?? '사용자',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      // Firestore 저장 실패해도 계속 진행
      rethrow; // 에러를 다시 던져서 호출자가 알 수 있도록
    }
  }

  // 이메일/비밀번호로 회원가입
  Future<UserCredential> signUpWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      // 사용자 정보 reload 및 Firestore 저장
      if (userCredential.user != null) {
        final user = userCredential.user!;
        
        // Firestore에 사용자 정보 저장
        try {
          await _saveUserToFirestore(user);
        } catch (e) {
          // Firestore 저장 실패해도 회원가입은 성공으로 처리
          // 보안 규칙 문제일 수 있으므로 에러만 로깅하고 계속 진행
        }
        
        // 사용자 정보 reload (authStateChanges 스트림 업데이트를 위해)
        await user.reload();
        
        // authStateChanges 스트림이 업데이트되도록 약간의 지연
        await Future.delayed(const Duration(milliseconds: 100));
      }
      
      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('회원가입 중 오류가 발생했습니다: $e');
    }
  }

  // 이메일/비밀번호로 로그인
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      // Firestore에 사용자 정보 업데이트 (없으면 생성)
      if (userCredential.user != null) {
        await _saveUserToFirestore(userCredential.user!);
      }
      
      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('로그인 중 오류가 발생했습니다: $e');
    }
  }

  // 로그아웃
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // 비밀번호 변경
  Future<void> updatePassword({
    required String newPassword,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        throw Exception('로그인된 사용자가 없습니다.');
      }
      
      await user.updatePassword(newPassword);
      // 비밀번호 변경 후 재인증이 필요할 수 있으므로 재로그인
      await user.reload();
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('비밀번호 변경 중 오류가 발생했습니다: $e');
    }
  }

  // 현재 비밀번호 확인 (재인증)
  Future<void> reauthenticateWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        throw Exception('로그인된 사용자가 없습니다.');
      }

      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('재인증 중 오류가 발생했습니다: $e');
    }
  }

  // 이메일 변경
  Future<void> updateEmail({
    required String newEmail,
    required String password,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null || user.email == null) {
        throw Exception('로그인된 사용자가 없습니다.');
      }

      // 현재 비밀번호로 재인증
      await reauthenticateWithPassword(
        email: user.email!,
        password: password,
      );

      // 이메일 변경
      // ignore: deprecated_member_use
      await user.updateEmail(newEmail);
      await user.reload();
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('이메일 변경 중 오류가 발생했습니다: $e');
    }
  }

  // 사용자 이름(Display Name) 변경
  Future<void> updateDisplayName({
    required String displayName,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        throw Exception('로그인된 사용자가 없습니다.');
      }

      // Firebase Authentication에 저장
      await user.updateDisplayName(displayName);
      await user.reload();

      // Firestore에도 저장 (Firebase Console에서 확인 가능)
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
          'uid': user.uid,
          'displayName': displayName,
          'email': user.email ?? '',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        // Firestore 저장 실패해도 계속 진행
      }
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('사용자 이름 변경 중 오류가 발생했습니다: $e');
    }
  }

  // 비밀번호 재설정 이메일 전송
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw Exception(_handleAuthException(e));
    } catch (e) {
      throw Exception('비밀번호 재설정 이메일 전송 중 오류가 발생했습니다: $e');
    }
  }

  // 에러 메시지 처리
  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return '비밀번호가 너무 약합니다.';
      case 'email-already-in-use':
        return '이미 사용 중인 이메일입니다.';
      case 'invalid-email':
        return '유효하지 않은 이메일 주소입니다.';
      case 'user-disabled':
        return '비활성화된 사용자입니다.';
      case 'user-not-found':
        return '등록되지 않은 이메일입니다.';
      case 'wrong-password':
        return '비밀번호가 잘못되었습니다.';
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return '이메일 또는 비밀번호가 잘못되었습니다.';
      case 'too-many-requests':
        return '너무 많은 요청이 발생했습니다. 나중에 다시 시도해주세요.';
      default:
        return '인증 오류가 발생했습니다: ${e.message ?? e.code}';
    }
  }
}

