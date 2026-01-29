import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'firestore_service.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;

  bool _initialized = false;

  // 알림 서비스 초기화
  Future<void> initialize() async {
    if (_initialized) return;

    // FCM만 사용하므로 timezone 초기화 불필요
    // tz.initializeTimeZones();
    // tz.setLocalLocation(tz.getLocation('Asia/Seoul'));

    // Android 초기화 설정
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    // iOS 초기화 설정
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Android 알림 채널 생성
    await _createNotificationChannel();

    // FCM 메시지를 로컬 알림으로 표시하기 위해 권한은 유지
    await _requestLocalNotificationPermissions();

    // FCM 권한 요청
    await _requestPermissions();

    // FCM 토큰 새로고침 리스너 설정 (토큰이 갱신될 때마다 처리)
    _firebaseMessaging.onTokenRefresh.listen((newToken) {
      // 토큰이 갱신되면 Firestore에 자동 업데이트
      _updateTokenInFirestore(newToken);
    });

    _initialized = true;
  }

  // 알림 탭 처리
  void _onNotificationTapped(NotificationResponse response) {
    // 알림을 탭했을 때의 동작 (필요시 구현)
  }

  // Android 알림 채널 생성
  Future<void> _createNotificationChannel() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'daily_bible_reading', // 채널 ID
      '성경 읽기 알림', // 채널 이름
      description: '매일 성경을 읽을 시간을 알려주는 알림', // 채널 설명
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidImplementation != null) {
      await androidImplementation.createNotificationChannel(channel);
    }
  }

  // 로컬 알림 권한 요청 (Android 13 이상)
  Future<void> _requestLocalNotificationPermissions() async {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidImplementation != null) {
      // 알림 권한 요청
      await androidImplementation.requestNotificationsPermission();

      // Android 12 이상에서 정확한 알림을 위한 권한 확인
      await androidImplementation.canScheduleExactNotifications();
    }
  }

  // FCM 권한 요청
  Future<void> _requestPermissions() async {
    try {
      await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      // 에러 무시
    }
  }

  // FCM만 사용하므로 로컬 알림 스케줄링은 제거됨
  // 알림은 Cloud Functions에서 FCM으로 전송됨

  // FCM 메시지를 로컬 알림으로 표시
  Future<void> showFCMNotification({
    required String title,
    required String body,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'daily_bible_reading',
          '성경 읽기 알림',
          channelDescription: '매일 성경을 읽을 시간을 알려주는 알림',
          importance: Importance.high,
          priority: Priority.high,
          showWhen: true,
        );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000), // 고유 ID
      title,
      body,
      notificationDetails,
    );
  }

  Future<String> _getDynamicNotificationBody() async {
    try {
      final auth = FirebaseAuth.instance;
      final user = auth.currentUser;

      if (user == null) {
        return '성경을 읽을 시간입니다. ^^';
      }

      final firestoreService = FirestoreService();
      final now = DateTime.now();
      final currentDate = DateFormat('yyyy-MM-dd').format(now);

      final bibleData = await firestoreService
          .getBibleReadingByDate(userId: user.uid, bibleYmd: currentDate)
          .timeout(const Duration(seconds: 3), onTimeout: () => null);

      if (bibleData != null) {
        final title = bibleData['title']?.toString() ?? '';
        if (title.isNotEmpty) {
          return '$title을 읽을 차례입니다.';
        }
      }

      return '성경을 읽을 시간입니다. ^^';
    } catch (e) {
      return '성경을 읽을 시간입니다. ^^';
    }
  }

  Future<void> showTestNotification() async {
    final body = await _getDynamicNotificationBody();
    await showFCMNotification(title: '성경 읽기 알림', body: body);
  }

  // FCM만 사용하므로 로컬 알림 취소는 불필요
  // 알림 취소는 Firestore에서 enabled를 false로 설정하면 됨

  // 알림 배지 제거 (앱이 열릴 때 호출)
  Future<void> clearNotificationBadge() async {
    if (!_initialized) {
      await initialize();
    }

    try {
      // Android에서 배지 제거 - 모든 알림을 제거하면 배지도 함께 제거됨
      await _localNotifications.cancelAll();
    } catch (e) {
      // 에러 발생 시 무시
    }
  }

  // FCM만 사용하므로 자정 재스케줄링 불필요
  // Cloud Functions에서 자동으로 알림을 전송함

  // FCM 토큰 가져오기
  Future<String?> getFCMToken() async {
    try {
      final token = await _firebaseMessaging.getToken();
      return token;
    } catch (e) {
      return null;
    }
  }

  // Firestore에 토큰 업데이트 (토큰 갱신 시 자동 호출)
  // 쓰기 할당량 절약을 위해 토큰이 실제로 변경되었을 때만 업데이트
  String? _lastSavedToken;
  Future<void> _updateTokenInFirestore(String newToken) async {
    try {
      // 토큰이 이전과 동일하면 업데이트하지 않음 (쓰기 할당량 절약)
      if (_lastSavedToken == newToken) {
        return;
      }

      // FirestoreService를 사용하여 토큰 업데이트
      // 주의: 순환 참조를 피하기 위해 직접 Firestore에 접근
      final firestore = FirebaseFirestore.instance;
      final auth = FirebaseAuth.instance;
      final user = auth.currentUser;

      if (user != null) {
        // 기존 토큰 확인 (읽기 1회)
        final doc = await firestore
            .collection('user_notifications')
            .doc(user.uid)
            .get();

        // 기존 토큰과 동일하면 업데이트하지 않음
        if (doc.exists) {
          final existingToken = doc.data()?['fcm_token']?.toString();
          if (existingToken == newToken) {
            _lastSavedToken = newToken;
            return;
          }
        }

        // 토큰이 실제로 변경되었을 때만 업데이트
        await firestore.collection('user_notifications').doc(user.uid).set({
          'fcm_token': newToken,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        _lastSavedToken = newToken;
      }
    } catch (e) {
      // 에러 무시
    }
  }
}
