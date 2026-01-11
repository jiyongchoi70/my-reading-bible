import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
// 웹 전용 import는 조건부로 처리 (모바일에서는 사용하지 않음)

class WatchScreen extends StatefulWidget {
  final String videoUrl;
  final String title;

  const WatchScreen({
    super.key,
    required this.videoUrl,
    required this.title,
  });

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  YoutubePlayerController? _controller;
  bool _isPlayerReady = false;
  String? _errorMessage;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    // 시스템 UI가 항상 보이도록 설정 (상단 상태 표시줄, 하단 네비게이션 바)
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [
        SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
        SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
      ],
    );
    _initializePlayer();
    // 10초 후 타임아웃 처리
    _timeoutTimer = Timer(const Duration(seconds: 20), () {
      if (mounted && !_isPlayerReady && _controller != null) {
        setState(() {
          _errorMessage = '영상 로딩 시간이 초과되었습니다. 네트워크 연결을 확인해주세요.';
        });
      }
    });
  }

  String? _webVideoId;
  
  Future<void> _initializePlayer() async {
    try {
      final videoId = YoutubePlayer.convertUrlToId(widget.videoUrl);
      if (videoId == null || videoId.isEmpty) {
        setState(() {
          _errorMessage = '유효하지 않은 YouTube URL입니다.';
        });
        return;
      }

      // 웹 환경에서는 youtube_player_flutter가 제대로 작동하지 않으므로
      // 웹에서는 플레이어를 초기화하지 않고 바로 준비 상태로 표시
      if (kIsWeb) {
        _webVideoId = videoId;
        if (mounted) {
          _timeoutTimer?.cancel();
          setState(() {
            _isPlayerReady = true;
          });
        }
        return;
      }

      // 자막 설정 불러오기
      bool captionsEnabled = false; // 기본값은 false
      try {
        final prefs = await SharedPreferences.getInstance();
        captionsEnabled = prefs.getBool('captions_enabled') ?? false;
      } catch (e) {
        // 에러 발생 시 기본값 사용
      }

      _controller = YoutubePlayerController(
        initialVideoId: videoId,
        flags: YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          enableCaption: captionsEnabled,
        ),
      )..addListener(_listener);
      
      // 플레이어가 생성되었으므로 즉시 렌더링하도록 setState 호출
      if (mounted) {
        setState(() {
          // 플레이어가 생성되었으므로 로딩 상태는 onReady에서 false로 변경
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = '플레이어 초기화 중 오류가 발생했습니다: $e';
      });
    }
  }
  
  // 웹 환경에서 YouTube iframe 위젯 생성
  Widget _buildWebPlayer() {
    // 웹이 아닌 경우 빈 위젯 반환 (모바일에서는 이 메서드가 호출되지 않음)
    if (!kIsWeb) {
      return const SizedBox.shrink();
    }
    
    if (_webVideoId == null || _webVideoId!.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    
    // 웹 전용 코드는 별도 파일로 분리 필요
    // 모바일에서는 kIsWeb 체크로 보호되므로 이 부분은 실행되지 않음
    return const Center(
      child: Text('웹 플레이어는 웹 빌드에서만 사용 가능합니다.'),
    );
  }


  void _listener() {
    if (!mounted || _controller == null) return;
    
    // 에러 상태 확인
    if (_controller!.value.hasError) {
      if (mounted) {
        setState(() {
          _errorMessage = '영상을 불러오는 중 오류가 발생했습니다.';
        });
      }
      return;
    }
    
    // 플레이어가 준비되었는지 확인 (isReady 상태 체크)
    if (!_isPlayerReady && _controller!.value.isReady) {
      if (mounted) {
        _timeoutTimer?.cancel();
        setState(() {
          _isPlayerReady = true;
        });
      }
      return;
    }
    
    if (_isPlayerReady && !_controller!.value.isFullScreen) {
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void deactivate() {
    _controller?.pause();
    // 화면을 벗어날 때 시스템 UI를 다시 보이도록 복원
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [
        SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
        SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
      ],
    );
    super.deactivate();
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _controller?.dispose();
    // 화면이 완전히 제거될 때 시스템 UI를 다시 보이도록 복원
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [
        SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
        SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
      ],
    );
    super.dispose();
  }

  int _getCurrentIndex() {
    // 현재 화면이 보기 화면이므로 인덱스는 항상 1 (보기)
    // 하지만 보기 탭이 제거되었으므로, 홈과 설정만 있음
    // 보기 화면에서는 홈을 기본으로 표시
    return 0;
  }

  void _onNavigationTap(int index) {
    // 시스템 UI를 다시 보이도록 복원
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [
        SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
        SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
      ],
    );
    
    if (index == 0) {
      // 홈 아이콘 클릭: WatchScreen을 닫고 이전 화면(MainNavigationScreen)으로 돌아감
      // 세로 모드로 고정
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      Navigator.pop(context);
    } else if (index == 1) {
      // 설정 아이콘 클릭: WatchScreen을 닫고 MainNavigationScreen의 설정 탭으로 바로 이동
      // 세로 모드로 고정
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      // WatchScreen을 닫고 MainNavigationScreen까지 모두 제거한 후 설정 탭으로 바로 이동
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (context) => const MainNavigationScreen(initialIndex: 1),
        ),
        (route) => false, // 모든 이전 라우트 제거
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrientationBuilder(
      builder: (context, orientation) {
        final isLandscape = orientation == Orientation.landscape;
        
        // 세로 모드일 때 시스템 UI 보이도록 설정, 가로 모드일 때는 숨김
        if (!isLandscape) {
          SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: [
              SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
              SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
            ],
          );
        } else {
          // 가로 모드일 때는 시스템 UI 숨김 (전체화면 효과)
          SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.immersiveSticky,
          );
        }
        
        return Scaffold(
          backgroundColor: Colors.white, // 배경색 명시적으로 설정
          // 가로 모드에서는 AppBar 숨김
          appBar: isLandscape
              ? null
              : AppBar(
                  title: Text(widget.title),
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () {
                      // 시스템 UI를 다시 보이도록 복원
                      SystemChrome.setEnabledSystemUIMode(
                        SystemUiMode.manual,
                        overlays: [
                          SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
                          SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
                        ],
                      );
                      // 세로 모드로 고정
                      SystemChrome.setPreferredOrientations([
                        DeviceOrientation.portraitUp,
                        DeviceOrientation.portraitDown,
                      ]);
                      Navigator.pop(context);
                    },
                  ),
                ),
          body: SafeArea(
            bottom: !isLandscape, // 세로 모드에서는 하단 SafeArea 활성화 (네비게이션 바 공간 확보)
            top: !isLandscape, // 가로 모드에서는 상단 SafeArea 비활성화, 세로 모드에서는 활성화
            child: Builder(
              builder: (context) {
                const kBottomNavigationBarHeight = 56.0;
                final mediaQuery = MediaQuery.of(context);
                
                // 가로 모드일 때만 하단 네비게이션 바 높이 추가
                final bottomPadding = isLandscape 
                    ? mediaQuery.padding.bottom + kBottomNavigationBarHeight + mediaQuery.viewInsets.bottom + 100.0
                    : 80.0; // 세로 모드는 기본 패딩만
                
                return Column(
                  children: [
                    // 유튜브 플레이어
                    // 가로 모드: 전체 화면 사용, 세로 모드: 고정 높이
                    isLandscape
                        ? Expanded(
                            child: Container(
                              color: Colors.black,
                              child: Stack(
                                children: [
                                  // 플레이어
                                  _errorMessage != null
                                      ? Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(16.0),
                                            child: Text(
                                              _errorMessage!,
                                              style: const TextStyle(color: Colors.white),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        )
                                      : kIsWeb
                                          ? _buildWebPlayer()
                                      : _controller != null
                                          ? YoutubePlayerBuilder(
                                              onExitFullScreen: () {
                                                // 전체화면 종료 시 처리
                                              },
                                              player: YoutubePlayer(
                                                controller: _controller!,
                                                showVideoProgressIndicator: true,
                                                progressIndicatorColor: Colors.red,
                                                progressColors: const ProgressBarColors(
                                                  playedColor: Colors.red,
                                                  handleColor: Colors.redAccent,
                                                ),
                                                onReady: () {
                                                  if (mounted) {
                                                    _timeoutTimer?.cancel();
                                                    setState(() {
                                                      _isPlayerReady = true;
                                                    });
                                                  }
                                                },
                                              ),
                                              builder: (context, player) {
                                                return player;
                                              },
                                            )
                                          : const Center(
                                              child: CircularProgressIndicator(color: Colors.white),
                                            ),
                                  // 가로 모드에서 뒤로가기 버튼 오버레이
                                  Positioned(
                                    top: 8,
                                    left: 8,
                                    child: SafeArea(
                                      child: IconButton(
                                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                                        onPressed: () {
                                          // 시스템 UI를 다시 보이도록 복원
                                          SystemChrome.setEnabledSystemUIMode(
                                            SystemUiMode.manual,
                                            overlays: [
                                              SystemUiOverlay.top,    // 상단 상태 표시줄 (날짜, 배터리 등)
                                              SystemUiOverlay.bottom,  // 하단 네비게이션 바 (홈 아이콘 등)
                                            ],
                                          );
                                          // 세로 모드로 고정
                                          SystemChrome.setPreferredOrientations([
                                            DeviceOrientation.portraitUp,
                                            DeviceOrientation.portraitDown,
                                          ]);
                                          Navigator.pop(context);
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Container(
                            color: Colors.black,
                            height: 250, // 세로 모드: 고정 높이
                            child: _errorMessage != null
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Text(
                                        _errorMessage!,
                                        style: const TextStyle(color: Colors.white),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  )
                                : kIsWeb
                                    ? _buildWebPlayer()
                                : _controller != null
                                    ? YoutubePlayerBuilder(
                                        onExitFullScreen: () {
                                          // 전체화면 종료 시 처리
                                        },
                                        player: YoutubePlayer(
                                          controller: _controller!,
                                          showVideoProgressIndicator: true,
                                          progressIndicatorColor: Colors.red,
                                          progressColors: const ProgressBarColors(
                                            playedColor: Colors.red,
                                            handleColor: Colors.redAccent,
                                          ),
                                          onReady: () {
                                            if (mounted) {
                                              _timeoutTimer?.cancel();
                                              setState(() {
                                                _isPlayerReady = true;
                                              });
                                            }
                                          },
                                        ),
                                        builder: (context, player) {
                                          return player;
                                        },
                                      )
                                    : const Center(
                                        child: CircularProgressIndicator(color: Colors.white),
                                      ),
                          ),
                    
                    // 비디오 정보 섹션 (가로 모드에서는 숨김)
                    if (!isLandscape)
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(16.0, 16.0, 16.0, bottomPadding),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 제목 및 정보
                              Text(
                                widget.title,
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(Icons.visibility, size: 16, color: Colors.grey.shade600),
                                  const SizedBox(width: 4),
                                  Text(
                                    '조회수',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Colors.grey.shade600,
                                        ),
                                  ),
                                  const SizedBox(width: 16),
                                  Icon(Icons.thumb_up, size: 16, color: Colors.grey.shade600),
                                  const SizedBox(width: 4),
                                  Text(
                                    '좋아요',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Colors.grey.shade600,
                                        ),
                                  ),
                                ],
                              ),
                              const Divider(height: 32),
                              
                              // 설명 섹션
                              Text(
                                '설명',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '이 영상은 성경 말씀을 읽고 묵상하는 내용입니다. '
                                '하나님의 말씀을 통해 영적인 양식을 받으시기 바랍니다.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _getCurrentIndex(),
            onTap: _onNavigationTap,
            type: BottomNavigationBarType.fixed,
            selectedItemColor: Colors.deepPurple,
            unselectedItemColor: Colors.grey,
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.home),
                label: '홈',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.settings),
                label: '설정',
              ),
            ],
          ),
        );
      },
    );
  }
}

