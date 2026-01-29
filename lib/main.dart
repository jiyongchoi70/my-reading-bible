import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'firebase_options.dart';
import 'screens/main_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/bible_room.dart';
import 'screens/auth_screen.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/notification_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// FCM 백그라운드 메시지 핸들러 (최상위 함수여야 함)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  // 백그라운드에서는 FCM이 자동으로 알림을 표시하므로
  // 로컬 알림을 추가로 표시하지 않음 (중복 방지)
  // FCM의 notification 필드가 있으면 시스템이 자동으로 알림 표시
}

// Crashlytics 백그라운드 에러 핸들러 (최상위 함수여야 함)
@pragma('vm:entry-point')
Future<void> _firebaseCrashlyticsBackgroundHandler(
  FlutterErrorDetails details,
) async {
  await FirebaseCrashlytics.instance.recordFlutterFatalError(details);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 디버그 모드에서만 에러 위젯 숨김 (릴리스에서는 정상 표시)
  if (kDebugMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return const SizedBox.shrink();
    };
  }

  // Android 시스템 로그 억제 (디버그 모드에서만)
  if (kDebugMode) {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) {
        final lowerMessage = message.toLowerCase();
        if (!lowerMessage.contains('frameevents') &&
            !lowerMessage.contains('updateacquirefence') &&
            !lowerMessage.contains('imagereader_jni') &&
            !lowerMessage.contains('unable to acquire a buffer item')) {
          originalDebugPrint(message, wrapWidth: wrapWidth);
        }
      }
    };
  }

  // 시스템 UI 설정 (즉시 실행)
  SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.deepPurple,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // [최적화] Firebase 초기화를 백그라운드에서 시작 (앱 시작을 블로킹하지 않음)
  // 원복 시: 아래와 같이 await를 사용하여 Firebase 초기화 완료를 기다린 후 runApp() 호출
  // 원래 코드 예시:
  //   await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  //   runApp(const MyApp());
  if (Firebase.apps.isEmpty) {
    // 비동기로 시작하여 앱 시작을 블로킹하지 않음
    Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
        .timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            if (Firebase.apps.isNotEmpty) {
              return Firebase.app();
            }
            throw TimeoutException(
              'Firebase 초기화 타임아웃',
              const Duration(seconds: 2),
            );
          },
        )
        .then((_) {
          // FCM 백그라운드 메시지 핸들러 등록
          FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler,
          );

          // Performance Monitoring 초기화 (자동으로 시작됨)
          // 디버그 모드에서는 비활성화, 릴리스/프로파일 모드에서만 활성화
          if (kReleaseMode || kProfileMode) {
            FirebasePerformance.instance.setPerformanceCollectionEnabled(true);
          } else {
            FirebasePerformance.instance.setPerformanceCollectionEnabled(false);
          }

          // Crashlytics 초기화 및 에러 핸들러 설정
          FlutterError.onError = (errorDetails) {
            // 디버그 모드에서는 콘솔에 출력하고 Crashlytics에는 기록하지 않음
            if (kDebugMode) {
              FlutterError.presentError(errorDetails);
            } else {
              // 릴리스 모드에서만 Crashlytics에 기록
              FirebaseCrashlytics.instance.recordFlutterFatalError(
                errorDetails,
              );
            }
          };

          // 플랫폼 레벨 에러 핸들러 설정
          PlatformDispatcher.instance.onError = (error, stack) {
            // 디버그 모드에서는 콘솔에 출력하고 Crashlytics에는 기록하지 않음
            if (kDebugMode) {
              return true; // 기본 에러 핸들러 실행
            } else {
              // 릴리스 모드에서만 Crashlytics에 기록
              FirebaseCrashlytics.instance.recordError(
                error,
                stack,
                fatal: true,
              );
              return true;
            }
          };
        })
        .catchError((e) {
          // Firebase 초기화 실패해도 앱은 계속 실행
        });
  }

  // 앱을 즉시 시작 (Firebase 초기화는 SplashScreen에서 완료 대기)
  runApp(const MyApp());

  // 비동기 초기화 시작 (앱 시작을 블로킹하지 않음)
  _initializeAsync();

  // DateFormat 초기화를 백그라운드에서 처리 (앱 시작을 블로킹하지 않음)
  initializeDateFormatting('ko_KR', null).catchError((e) {
    // 초기화 실패는 무시 (나중에 필요할 때 다시 시도)
  });
}

// 비동기 초기화 함수 (앱 시작을 블로킹하지 않음)
Future<void> _initializeAsync() async {
  try {
    // AdMob 초기화 (비동기)
    MobileAds.instance
        .initialize()
        .then((_) {
          // AdMob 초기화 완료 후 FCM 설정
          _setupFCM();
        })
        .catchError((e) {
          // AdMob 초기화 실패해도 FCM 설정은 진행
          _setupFCM();
        });
  } catch (e) {
    // 에러가 발생해도 FCM 설정은 진행
    _setupFCM();
  }
}

Future<void> _setupFCM() async {
  try {
    final notificationService = NotificationService();
    await notificationService.initialize();

    // 포그라운드에서 FCM 메시지를 받았을 때 로컬 알림으로 표시
    // Android는 포그라운드에서 FCM이 자동으로 알림을 표시하지 않으므로
    // 포그라운드에서는 로컬 알림으로 표시해야 함
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      if (message.notification != null) {
        // 포그라운드에서는 로컬 알림으로 표시
        await notificationService.showFCMNotification(
          title: message.notification!.title ?? '성경 읽기 알림',
          body: message.notification!.body ?? '성경 읽을 시간입니다. ^^',
        );
      }
    });
  } catch (e) {
    // 에러 무시
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '365일 읽기 플랜',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ko', 'KR'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ko', 'KR'), Locale('en', 'US')],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white, // 초기 배경색을 흰색으로 설정
        appBarTheme: const AppBarTheme(
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.deepPurple,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white, // 다크 모드에서도 흰색 배경 유지
        appBarTheme: const AppBarTheme(
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.deepPurple,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
        ),
      ),
      themeMode: ThemeMode.light, // 항상 라이트 모드 사용
      home: const SplashScreen(),
    );
  }
}

// 스플래시 화면 (앱 초기화 중 프로그래스바 표시)
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    // 다음 프레임에서 초기화 시작하여 build가 먼저 실행되도록 함
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 이미지 프리캐시 (MediaQuery가 준비된 후 실행)
    precacheImage(const AssetImage('assets/app_icon.png'), context);
  }

  Future<void> _initializeApp() async {
    // [최적화] 프로그래스바 즉시 100%로 설정하여 빠른 화면 전환
    // 원복 시: 실제 초기화 진행률에 따라 프로그래스바 업데이트
    // 예: _progress = 0.0으로 시작하고 각 단계마다 증가 (0.3, 0.6, 1.0 등)
    if (mounted) {
      setState(() {
        _progress = 1.0;
      });
    }

    // Firebase 초기화가 완료될 때까지 대기 (main()에서 시작했지만 완료 대기)
    if (Firebase.apps.isEmpty) {
      // Firebase 초기화가 진행 중이면 완료될 때까지 대기
      int retryCount = 0;
      const maxRetries = 20; // 최대 2초 대기 (100ms * 20)

      while (Firebase.apps.isEmpty && retryCount < maxRetries) {
        await Future.delayed(const Duration(milliseconds: 100));
        retryCount++;
        if (!mounted) return;
      }

      // 여전히 초기화되지 않았으면 직접 초기화 시도
      if (Firebase.apps.isEmpty) {
        try {
          await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          ).timeout(
            const Duration(seconds: 2),
            onTimeout: () {
              if (Firebase.apps.isNotEmpty) {
                return Firebase.app();
              }
              throw TimeoutException(
                'Firebase 초기화 타임아웃',
                const Duration(seconds: 2),
              );
            },
          );

          // FCM 백그라운드 메시지 핸들러 등록
          FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler,
          );

          // Performance Monitoring 초기화 (자동으로 시작됨)
          // 디버그 모드에서는 비활성화, 릴리스/프로파일 모드에서만 활성화
          if (kReleaseMode || kProfileMode) {
            FirebasePerformance.instance.setPerformanceCollectionEnabled(true);
          } else {
            FirebasePerformance.instance.setPerformanceCollectionEnabled(false);
          }

          // Crashlytics 초기화 및 에러 핸들러 설정
          FlutterError.onError = (errorDetails) {
            // 디버그 모드에서는 콘솔에 출력하고 Crashlytics에는 기록하지 않음
            if (kDebugMode) {
              FlutterError.presentError(errorDetails);
            } else {
              // 릴리스 모드에서만 Crashlytics에 기록
              FirebaseCrashlytics.instance.recordFlutterFatalError(
                errorDetails,
              );
            }
          };

          // 플랫폼 레벨 에러 핸들러 설정
          PlatformDispatcher.instance.onError = (error, stack) {
            // 디버그 모드에서는 콘솔에 출력하고 Crashlytics에는 기록하지 않음
            if (kDebugMode) {
              return true; // 기본 에러 핸들러 실행
            } else {
              // 릴리스 모드에서만 Crashlytics에 기록
              FirebaseCrashlytics.instance.recordError(
                error,
                stack,
                fatal: true,
              );
              return true;
            }
          };
        } catch (e) {
          // Firebase 초기화 실패해도 앱은 계속 실행
        }
      }
    }

    // 비동기 초기화 시작 (앱 시작을 블로킹하지 않음)
    _initializeAsync();

    // Firebase 초기화 완료 후 AuthWrapper로 전환
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const AuthWrapper()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 앱 로고 이미지 (const로 최적화)
            const Image(
              image: AssetImage('assets/app_icon.png'),
              width: 120,
              height: 120,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 24),
            // 앱 이름
            const Text(
              '365일 읽기 플랜',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
            const SizedBox(height: 48),
            // 프로그래스바
            SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                value: _progress,
                backgroundColor: Colors.grey.shade200,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  Colors.deepPurple,
                ),
                minHeight: 4,
              ),
            ),
            const SizedBox(height: 16),
            // 프로그래스 텍스트
            Text(
              '${(_progress * 100).toInt()}%',
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

// 인증 상태에 따라 화면을 전환하는 위젯
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final _authService = AuthService();
  int? _initialTabIndex; // null로 초기화하여 확인 완료 전까지는 화면 표시 안 함
  bool _isCheckingBibleStart = false;
  bool _bibleStartChecked = false; // bible_start 확인 완료 여부
  String? _lastCheckedUserId; // 마지막으로 확인한 사용자 UID

  @override
  void initState() {
    super.initState();
    // 사용자 확인을 즉시 실행하여 빠른 시작
    // 다음 프레임에서 실행하여 UI가 먼저 표시되도록 함
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUserAndNavigate();
    });

    // 주기적으로 사용자 상태 확인 (스트림이 업데이트되지 않을 경우 대비)
    _authService.authStateChanges.listen((user) {
      if (mounted) {
        _checkUserAndNavigate();
      }
    });
  }

  void _checkUserAndNavigate() {
    final currentUser = _authService.currentUser;

    // 사용자가 변경되었으면 상태 초기화
    if (currentUser != null && currentUser.uid != _lastCheckedUserId) {
      // 상태 초기화 (mounted 체크 전에)
      _lastCheckedUserId = currentUser.uid;
      _isCheckingBibleStart = false;
      _bibleStartChecked = false;
      _initialTabIndex = null; // 확인 완료 전까지는 null

      // bible_start 확인 시작
      if (!_isCheckingBibleStart) {
        _isCheckingBibleStart = true;
        _checkBibleStart();
      }

      // setState 호출하여 UI 업데이트
      if (mounted) {
        setState(() {});
      }
    } else if (currentUser == null && _lastCheckedUserId != null) {
      // 로그아웃된 경우 상태 초기화
      _lastCheckedUserId = null;
      _isCheckingBibleStart = false;
      _bibleStartChecked = false;
      _initialTabIndex = null;

      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Firebase가 초기화되지 않았으면 로딩 화면 표시 (하얀색 배경 유지)
    if (Firebase.apps.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final currentUser = _authService.currentUser;

    // 로그인된 경우 bible_start 확인 후 화면 결정
    if (currentUser != null) {
      // bible_start 확인이 완료되지 않았으면 로딩 화면 표시
      if (!_bibleStartChecked || _initialTabIndex == null) {
        return const Scaffold(
          backgroundColor: Colors.white,
          body: Center(child: CircularProgressIndicator()),
        );
      }

      // 확인이 완료되면 _initialTabIndex에 따라 화면 표시
      return MainNavigationScreen(initialIndex: _initialTabIndex);
    }

    // 로그인되지 않은 경우 즉시 로그인 화면 표시
    return const AuthScreen();
  }

  // bible_start 컬렉션 확인 - 항상 홈 화면으로 이동
  void _checkBibleStart() {
    // 항상 홈 화면으로 이동 (빠른 화면 전환)
    // bible_start 조회는 MainNavigationScreen에서 백그라운드로 처리
    _initialTabIndex = 0;
    _bibleStartChecked = true;
    _updateState();
  }

  // 상태 업데이트 (mounted 확인 후 setState 호출)
  void _updateState() {
    if (mounted) {
      setState(() {});
    } else {
      // mounted가 false이면 다음 프레임에서 시도
      Future.microtask(() {
        if (mounted) {
          setState(() {});
        } else {
          // 여전히 mounted가 false이면 조금 더 기다림
          Future.delayed(const Duration(milliseconds: 100), () {
            if (mounted) {
              setState(() {});
            }
          });
        }
      });
    }
  }
}

class MainNavigationScreen extends StatefulWidget {
  final int? initialIndex;
  final bool? showCompleteReadingSnackBar;

  const MainNavigationScreen({
    super.key,
    this.initialIndex,
    this.showCompleteReadingSnackBar = false,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  late final List<Widget> _screens; // getter 대신 필드로 변경하여 재사용
  final GlobalKey _mainScreenKey = GlobalKey();
  final GlobalKey _bibleRoomScreenKey = GlobalKey();
  final GlobalKey _settingsScreenKey = GlobalKey();
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  bool _bibleStartMessageShown = false; // bible_start 없음 메시지 표시 여부

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialIndex ?? 0;
    // 화면을 한 번만 생성하여 재사용 (탭 변경 시 재생성 방지)
    _screens = [
      MainScreen(key: _mainScreenKey),
      BibleRoomScreen(key: _bibleRoomScreenKey),
      SettingsScreen(
        key: _settingsScreenKey,
        showCompleteReadingSnackBar:
            widget.showCompleteReadingSnackBar ?? false,
      ),
    ];

    // 앱이 열릴 때 알림 배지 제거
    _clearNotificationBadge();

    // 초기 인덱스가 설정 화면(2)이면 체크
    if (_currentIndex == 2) {
      _checkBibleStartAndShowMessage();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // FCM만 사용하므로 자정 재스케줄링 불필요
    // Cloud Functions에서 자동으로 알림을 전송함
  }

  // 알림 배지 제거
  Future<void> _clearNotificationBadge() async {
    try {
      final notificationService = NotificationService();
      await notificationService.clearNotificationBadge();
    } catch (e) {
      // 에러 발생 시 무시
    }
  }

  @override
  void didUpdateWidget(MainNavigationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // initialIndex가 변경되면 탭 업데이트
    if (widget.initialIndex != null && widget.initialIndex != _currentIndex) {
      setState(() {
        _currentIndex = widget.initialIndex!;
      });
    }
    // showCompleteReadingSnackBar가 변경되면 SettingsScreen 업데이트
    if (widget.showCompleteReadingSnackBar !=
        oldWidget.showCompleteReadingSnackBar) {
      _screens[2] = SettingsScreen(
        key: _settingsScreenKey,
        showCompleteReadingSnackBar:
            widget.showCompleteReadingSnackBar ?? false,
      );
    }
  }

  void changeTab(int index) {
    if (mounted) {
      setState(() {
        _currentIndex = index;
      });
    }
  }

  String get _appBarTitle {
    if (_currentIndex == 0) {
      return '365일 읽기 플랜';
    } else if (_currentIndex == 1) {
      return '성경방';
    } else if (_currentIndex == 2) {
      return '설정';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // 배경색 명시적으로 설정
      appBar: AppBar(
        title: Text(_appBarTitle),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        actions: null,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.deepPurple, // 상태바 색상을 AppBar와 동일하게
          statusBarIconBrightness: Brightness.light, // 아이콘 밝게
          statusBarBrightness: Brightness.dark, // iOS용
        ),
      ),
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          final previousIndex = _currentIndex;
          setState(() {
            _currentIndex = index;
          });

          // 설정 화면(2)으로 이동할 때 bible_start 체크 및 메시지 표시
          if (index == 2 && previousIndex != 2) {
            _checkBibleStartAndShowMessage();
          }

          // 설정 화면에서 홈 화면으로 이동할 때 데이터 새로고침
          if (index == 0 && previousIndex == 2) {
            final mainScreenState = _mainScreenKey.currentState;
            if (mainScreenState != null) {
              try {
                (mainScreenState as dynamic).refresh();
              } catch (e) {}
            }
          }

          // 홈 또는 설정에서 성경방으로 이동할 때 ListView만 새로고침
          if (index == 1 && (previousIndex == 0 || previousIndex == 2)) {
            final bibleRoomScreenState = _bibleRoomScreenKey.currentState;
            if (bibleRoomScreenState != null) {
              try {
                (bibleRoomScreenState as dynamic).refreshMembers();
              } catch (e) {}
            }
          }
        },
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.deepPurple,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: '홈'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: '성경방'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }

  // 설정 화면으로 이동할 때 bible_start 체크 및 메시지 표시
  Future<void> _checkBibleStartAndShowMessage() async {
    final user = _authService.currentUser;
    if (user == null) {
      return;
    }

    try {
      // 전역 캐시 확인
      final cachedBibleStartValue = FirestoreService.bibleStartCache;
      Map<String, dynamic>? bibleStart;

      if (cachedBibleStartValue == 'N') {
        // 캐시에 'N'이면 bible_start가 없음
        bibleStart = null;
      } else if (cachedBibleStartValue == 'Y') {
        // 캐시에 'Y'이면 bible_start가 있음 (실제 데이터는 필요 없음)
        bibleStart = <String, dynamic>{};
      } else {
        // 캐시가 없으면 조회
        bibleStart = await _firestoreService.getBibleStart(userId: user.uid);
      }

      if (bibleStart == null) {
        _bibleStartMessageShown = false;
        if (mounted) {
          // 화면이 완전히 빌드된 후 팝업 메시지 표시
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && context.mounted) {
              showDialog(
                context: context,
                builder: (BuildContext context) {
                  return AlertDialog(
                    title: const Text('알림'),
                    content: const Text('성경읽기 시작일에서 시작일을 선택해 주세요.'),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          // 확인 버튼 클릭 시 날짜 선택 다이얼로그 열기
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            final settingsScreenState =
                                _settingsScreenKey.currentState;
                            if (settingsScreenState != null) {
                              try {
                                (settingsScreenState as dynamic)
                                    .selectStartDate();
                              } catch (e) {
                                // 메서드가 없으면 무시
                              }
                            }
                          });
                        },
                        child: const Text('확인'),
                      ),
                    ],
                  );
                },
              );
            }
          });
        }
      }
    } catch (e) {
      // 에러 발생 시 무시
    }
  }
}
