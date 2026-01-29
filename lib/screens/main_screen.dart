import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'watch_screen.dart';
import '../services/firestore_service.dart';
import '../main.dart';

// kBottomNavigationBarHeight 상수 정의 (Material Design 기본값)
const double kBottomNavigationBarHeight = 56.0;

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with AutomaticKeepAliveClientMixin {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  CalendarFormat _calendarFormat = CalendarFormat.month;
  Map<String, bool> _watchItemStates = {};
  final FirestoreService _firestoreService = FirestoreService();
  bool _isLoadingBibleReading = false; // 성경 읽기 데이터 로딩 중 여부
  String _recentWatchTitle = '';
  String _recentWatchUrl = '';
  String? _currentBibleUrl;
  String? _currentTypeId; // 현재 선택된 날짜의 type_id
  String? _currentMeditation; // 현재 선택된 날짜의 한줄묵상
  Set<String> _completedDates =
      {}; // complete_yn = 'Y'인 날짜들 (YYYY-MM-DD 형식) - 현재 월만
  Set<String> _completedDatesCache = {}; // 전체 완료된 날짜 캐시 (메모리)
  String? _lastLoadedMonth; // 마지막으로 로드한 월 (YYYY-MM 형식)
  bool _isInitialized = false; // 초기화 여부 플래그
  BannerAd? _bannerAd;
  bool _isAdLoaded = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (!_isInitialized) {
      _isInitialized = true;
      _initializeScreen();
    }
    if (!kIsWeb) {
      _initializeAd();
    }
  }

  Future<void> _initializeAd() async {
    if (kIsWeb) return;

    try {
      await MobileAds.instance.initialize();
    } catch (e) {}

    _loadBannerAd();
  }

  void _loadBannerAd() {
    if (kIsWeb) return;

    _bannerAd?.dispose();
    _bannerAd = BannerAd(
      adUnitId: 'ca-app-pub-2130271277831492/4219053741',
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) {
            setState(() {
              _isAdLoaded = true;
            });
          }
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _bannerAd = null;
          if (mounted) {
            setState(() {
              _isAdLoaded = false;
            });
          }
        },
      ),
    );
    _bannerAd?.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  // 화면 초기화 (화면을 먼저 표시하고 데이터는 백그라운드에서 로드)
  Future<void> _initializeScreen() async {
    // 화면을 먼저 표시하기 위해 다음 프레임에서 데이터 로드 시작
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadData(); // 백그라운드에서 데이터 로드
      }
    });
  }

  // 외부에서 호출할 수 있는 새로고침 메서드
  void refresh() {
    if (mounted) {
      _loadData();
    }
  }

  // Firestore에서 데이터 불러오기 (화면을 먼저 표시하고 백그라운드에서 로드)
  void _loadData() {
    if (!mounted) return;

    // 화면은 이미 표시되었고, 데이터는 백그라운드에서 비동기로 로드
    // await를 사용하지 않아서 화면이 블로킹되지 않음
    _loadCompletedDates().catchError((e) {
      // 완료된 날짜 로드 오류 (무시)
    });

    // 성경 읽기 데이터 로딩 시작
    if (mounted) {
      setState(() {
        _isLoadingBibleReading = true;
      });
    }

    _loadSelectedDayBibleReading()
        .timeout(
          const Duration(seconds: 8), // 2초 -> 8초로 증가
          onTimeout: () {
            if (mounted) {
              setState(() {
                _isLoadingBibleReading = false;
                _recentWatchTitle = '';
                _recentWatchUrl = '';
                _currentBibleUrl = null;
              });
            }
          },
        )
        .catchError((e) {
          // 데이터 불러오기 오류
          if (mounted) {
            setState(() {
              _isLoadingBibleReading = false;
              _recentWatchTitle = '';
              _recentWatchUrl = '';
              _currentBibleUrl = null;
            });
          }
        });
  }

  // 현재 포커스된 월의 완료된 날짜들 로드 (캐싱 적용)
  Future<void> _loadCompletedDates() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return;
    }

    try {
      // 현재 월의 첫날과 마지막날 계산
      final firstDay = DateTime(_focusedDay.year, _focusedDay.month, 1);
      final lastDay = DateTime(_focusedDay.year, _focusedDay.month + 1, 0);

      final startDate = DateFormat('yyyy-MM-dd').format(firstDay);
      final endDate = DateFormat('yyyy-MM-dd').format(lastDay);
      final currentMonth = DateFormat('yyyy-MM').format(_focusedDay);

      // 캐시가 있고 같은 월이면 캐시에서 필터링하여 사용
      if (_completedDatesCache.isNotEmpty && _lastLoadedMonth == currentMonth) {
        final filteredDates = _completedDatesCache.where((date) {
          return date.compareTo(startDate) >= 0 && date.compareTo(endDate) <= 0;
        }).toSet();

        if (mounted) {
          setState(() {
            _completedDates = filteredDates;
          });
        }
        return; // 캐시 사용, Firestore 조회 건너뛰기
      }

      // 캐시가 없거나 다른 월이면 Firestore에서 조회
      final completedDates = await _firestoreService
          .getCompletedDates(
            userId: user.uid,
            startDate: startDate,
            endDate: endDate,
          )
          .timeout(
            const Duration(seconds: 2), // 8초 -> 2초로 단축
            onTimeout: () {
              return <String>{};
            },
          );

      // 캐시 업데이트 (기존 캐시에 새 데이터 병합)
      _completedDatesCache.addAll(completedDates);
      _lastLoadedMonth = currentMonth;

      if (mounted) {
        setState(() {
          _completedDates = completedDates;
        });
      }
    } catch (e) {
      // 에러가 발생해도 빈 Set으로 설정하여 무한 로딩 방지
      if (mounted) {
        setState(() {
          _completedDates = {};
        });
      }
    }
  }

  // 선택된 날짜의 성경 읽기 데이터 불러오기
  // SELECT bu.bible_id as p_bible_id, bu.seq as p_seq,
  //        bu.title as p_title, bu.url as p_url
  // FROM bible_url bu, bible_reading br
  // WHERE 1 = 1
  //   AND bu.bible_id = br.bible_id
  //   AND br.bible_ymd = 선택된 날짜
  //   AND br.user_id = 로그인 사용자
  Future<void> _loadSelectedDayBibleReading() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _recentWatchTitle = '';
          _recentWatchUrl = '';
          _currentBibleUrl = null;
        });
      }
      return;
    }

    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);

      // 성경 읽기 데이터와 묵상을 동시에 불러오기
      final results = await Future.wait([
        _firestoreService
            .getBibleReadingByDate(userId: user.uid, bibleYmd: dateStr)
            .timeout(
              const Duration(seconds: 8), // 2초 -> 8초로 증가
              onTimeout: () {
                return null;
              },
            ),
        _firestoreService.getMeditation(userId: user.uid, bibleYmd: dateStr),
      ]);

      final bibleData = results[0] as Map<String, dynamic>?;
      final meditation = results[1] as String?;

      if (!mounted) return;

      if (bibleData != null) {
        final seq = bibleData['seq'] ?? '';
        final title = bibleData['title'] ?? '';
        final url = bibleData['url'] ?? '';
        final completeYn = bibleData['complete_yn']?.toString() ?? 'N';
        final typeId = bibleData['type_id']?.toString() ?? '';

        // seq||'회차' 형식으로 표시
        final seqText = seq.isNotEmpty ? '$seq회차' : '';

        // bible_reading 컬렉션의 complete_yn 값으로 Switch 상태 설정
        final isRead = completeYn == 'Y';

        if (mounted) {
          setState(() {
            _isLoadingBibleReading = false;
            _recentWatchTitle = seqText;
            _recentWatchUrl = title;
            _currentBibleUrl = url;
            _currentTypeId = typeId;
            _watchItemStates[title] = isRead;
            _currentMeditation = meditation;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoadingBibleReading = false;
            _recentWatchTitle = '';
            _recentWatchUrl = '';
            _currentBibleUrl = null;
            _currentMeditation = meditation;
          });
        }
      }
    } catch (e) {
      // 데이터 로드 오류
      if (mounted) {
        setState(() {
          _isLoadingBibleReading = false;
          _recentWatchTitle = '';
          _recentWatchUrl = '';
          _currentBibleUrl = null;
        });
      }
    }
  }

  // 날짜 포맷 변환 (YYYY-MM-DD)
  String _formatDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  // 완료된 읽기 개수 확인 및 1독 완료 처리
  // SELECT count(br.user_id) p_cnt
  // FROM bible_reading br
  // WHERE br.user_id = userId
  //   AND br.complete_yn = 'Y'
  // p_cnt가 totalDays이면 1독 완료 처리
  Future<void> _checkCompleteReading(String userId) async {
    try {
      // complete_yn = 'Y'인 문서 개수 조회
      final completeCount = await _firestoreService.getCompleteReadingCount(
        userId: userId,
      );

      // total_days와 비교하여 완독 여부 확인
      final totalDays = FirestoreService.totalDays;
      if (totalDays == null || completeCount != totalDays) {
        return;
      }

      // total_days와 일치하면 1독 완료 처리
      if (!mounted) return;

      // Alert 다이얼로그 표시
      final shouldProceed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('축하합니다!'),
            content: const Text(
              '1독을 축하드립니다.\n설정 화면으로 이동하여\n성경읽기 시작일을\n설정해 주세요.',
              style: TextStyle(fontSize: 18),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop(true);
                },
                child: const Text('확인', style: TextStyle(fontSize: 16)),
              ),
            ],
          );
        },
      );

      if (shouldProceed != true) {
        return;
      }

      // type_id 확인
      if (_currentTypeId == null || _currentTypeId!.isEmpty) {
        return;
      }

      // bible_history의 complete_reading +1
      await _firestoreService.incrementBibleHistoryCompleteReading(
        userId: userId,
        typeId: _currentTypeId!,
      );

      // bible_reading 컬렉션의 모든 문서 삭제
      await _firestoreService.deleteAllBibleReading(userId: userId);

      // 설정 화면으로 이동 (MainNavigationScreen의 탭 변경)
      if (mounted) {
        // MainNavigationScreen으로 이동하면서 탭 인덱스를 1로 설정
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => MainNavigationScreen(
              initialIndex: 1,
              showCompleteReadingSnackBar: true,
            ),
          ),
          (route) => false, // 모든 이전 라우트 제거
        );
      }
    } catch (e) {
      // 1독 완료 처리 오류
    }
  }

  static final List<int> _years = List.generate(11, (index) => 2020 + index);
  static final List<int> _months = List.generate(12, (index) => index + 1);
  static final List<DropdownMenuItem<int>> _yearItems = _years
      .map((year) => DropdownMenuItem<int>(value: year, child: Text('$year년')))
      .toList();
  static final List<DropdownMenuItem<int>> _monthItems = _months
      .map(
        (month) => DropdownMenuItem<int>(value: month, child: Text('$month월')),
      )
      .toList();

  Future<void> _selectYearMonth() async {
    int selectedYear = _focusedDay.year;
    int selectedMonth = _focusedDay.month;

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('년/월 선택'),
              content: SizedBox(
                width: 300,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 년도 선택
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        const Text('년도: ', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButton<int>(
                            value: selectedYear,
                            isExpanded: true,
                            items: _yearItems,
                            onChanged: (value) {
                              if (value != null) {
                                setDialogState(() {
                                  selectedYear = value;
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 월 선택
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        const Text('월: ', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButton<int>(
                            value: selectedMonth,
                            isExpanded: true,
                            items: _monthItems,
                            onChanged: (value) {
                              if (value != null) {
                                setDialogState(() {
                                  selectedMonth = value;
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('취소'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final newFocusedDay = DateTime(
                      selectedYear,
                      selectedMonth,
                      1,
                    );
                    setState(() {
                      _focusedDay = newFocusedDay;
                    });
                    // 월이 변경되면 완료된 날짜들 다시 로드
                    _loadCompletedDates();
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('확인'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // AutomaticKeepAliveClientMixin을 위해 필요
    // Scaffold와 AppBar 제거 - MainNavigationScreen에서 관리
    return Container(
      color: Colors.white, // 배경색 명시적으로 설정
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 16.0),
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            // 달력 섹션
            Card(
              elevation: 2,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () {
                            setState(() {
                              _focusedDay = DateTime(
                                _focusedDay.year,
                                _focusedDay.month - 1,
                              );
                            });
                            // 월이 변경되면 완료된 날짜들 다시 로드
                            _loadCompletedDates();
                          },
                        ),
                        GestureDetector(
                          onTap: () => _selectYearMonth(),
                          child: Text(
                            '${_focusedDay.year}년 ${_focusedDay.month}월',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () {
                            setState(() {
                              _focusedDay = DateTime(
                                _focusedDay.year,
                                _focusedDay.month + 1,
                              );
                            });
                            // 월이 변경되면 완료된 날짜들 다시 로드
                            _loadCompletedDates();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    TableCalendar(
                      firstDay: DateTime.utc(2020, 1, 1),
                      lastDay: DateTime.utc(2030, 12, 31),
                      focusedDay: _focusedDay,
                      selectedDayPredicate: (day) {
                        return isSameDay(_selectedDay, day);
                      },
                      calendarFormat: _calendarFormat,
                      startingDayOfWeek: StartingDayOfWeek.sunday,
                      locale: 'ko_KR',
                      availableCalendarFormats: const {
                        CalendarFormat.month: '월',
                      },
                      headerVisible: false,
                      daysOfWeekHeight: 20,
                      daysOfWeekStyle: const DaysOfWeekStyle(
                        weekdayStyle: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        weekendStyle: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onDaySelected: (selectedDay, focusedDay) async {
                        if (!isSameDay(_selectedDay, selectedDay)) {
                          if (!mounted) return;

                          // 날짜만 먼저 업데이트 (깜빡임 방지)
                          setState(() {
                            _selectedDay = selectedDay;
                            _focusedDay = focusedDay;
                            // _isLoading은 변경하지 않음 (기존 콘텐츠 유지)
                          });

                          // 날짜 변경 시 로딩 상태 설정
                          if (mounted) {
                            setState(() {
                              _isLoadingBibleReading = true;
                            });
                          }

                          try {
                            // 선택된 날짜의 성경 읽기 데이터 불러오기
                            await _loadSelectedDayBibleReading().timeout(
                              const Duration(seconds: 8),
                              onTimeout: () {
                                if (mounted) {
                                  setState(() {
                                    _isLoadingBibleReading = false;
                                    _recentWatchTitle = '';
                                    _recentWatchUrl = '';
                                    _currentBibleUrl = null;
                                  });
                                }
                              },
                            );
                          } catch (e) {
                            if (mounted) {
                              setState(() {
                                _isLoadingBibleReading = false;
                                _recentWatchTitle = '';
                                _recentWatchUrl = '';
                                _currentBibleUrl = null;
                              });
                            }
                          }
                          // _isLoading은 변경하지 않음 (깜빡임 방지)
                        }
                      },
                      onPageChanged: (focusedDay) {
                        setState(() {
                          _focusedDay = focusedDay;
                        });
                        // 월이 변경되면 완료된 날짜들 다시 로드
                        _loadCompletedDates();
                      },
                      eventLoader: (day) {
                        // complete_yn = 'Y'인 날짜에 이벤트 표시
                        final dateStr = DateFormat('yyyy-MM-dd').format(day);
                        final hasEvent = _completedDates.contains(dateStr);
                        if (hasEvent) {
                          return [1]; // 이벤트가 있음을 나타내는 값
                        }
                        return [];
                      },
                      calendarBuilders: CalendarBuilders(
                        markerBuilder: (context, date, events) {
                          final dateStr = DateFormat('yyyy-MM-dd').format(date);
                          final hasCompleted = _completedDates.contains(
                            dateStr,
                          );

                          if (hasCompleted) {
                            return Positioned(
                              top: 35,
                              bottom: 1,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Image.asset(
                                  'assets/celebration_emoji.png', // 이미지 파일 경로
                                  width: 24,
                                  height: 24,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            );
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 최근 시청 섹션
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '오늘 읽을 말씀 (${_selectedDay.month}월 ${_selectedDay.day}일)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 8),
                // 최근 시청 목록 (화면을 먼저 표시하고 데이터는 백그라운드에서 로드)
                _buildRecentWatchItem(
                  context,
                  _recentWatchTitle,
                  _recentWatchUrl,
                ),
                Row(
                  children: [
                    const Text(
                      '한줄묵상',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () {
                        _showMeditationDialog(context);
                      },
                    ),
                  ],
                ),
                if (_currentMeditation != null &&
                    _currentMeditation!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  SizedBox(
                    width: double.infinity,
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _currentMeditation!,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.black87,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),

            // 배너 광고
            if (_bannerAd != null && _isAdLoaded)
              Container(
                alignment: Alignment.center,
                width: _bannerAd!.size.width.toDouble(),
                height: _bannerAd!.size.height.toDouble(),
                margin: const EdgeInsets.only(top: 16, bottom: 8),
                child: AdWidget(ad: _bannerAd!),
              ),
          ],
        ),
      ),
    );
  }

  // 유튜브 화면으로 이동하는 메서드
  void _navigateToWatchScreen(
    BuildContext context,
    String watchUrl,
    String displayTitle,
  ) {
    if (watchUrl.isEmpty || watchUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('영상 URL이 없습니다.'),
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!mounted) {
      return;
    }

    // Navigator.push를 즉시 실행
    try {
      final navigatorContext = context;
      Navigator.push(
            navigatorContext,
            MaterialPageRoute(
              builder: (context) {
                return WatchScreen(videoUrl: watchUrl, title: displayTitle);
              },
            ),
          )
          .then((result) {
            if (result != null && result is int) {
              final navigationState = navigatorContext
                  .findAncestorStateOfType<State<MainNavigationScreen>>();
              if (navigationState != null && navigationState.mounted) {
                (navigationState as dynamic).changeTab(result);
              }
            }
          })
          .catchError((e) {
            if (!mounted) return;
            ScaffoldMessenger.of(navigatorContext).showSnackBar(
              SnackBar(
                content: Text('화면 이동 중 오류가 발생했습니다: $e'),
                duration: const Duration(seconds: 3),
                backgroundColor: Colors.red,
              ),
            );
          });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('화면 이동 중 오류가 발생했습니다: $e'),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildRecentWatchItem(
    BuildContext context,
    String title,
    String videoUrl,
  ) {
    // 로딩 중일 때는 로딩 인디케이터 표시
    if (_isLoadingBibleReading) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: const ListTile(
          leading: CircularProgressIndicator(),
          title: Text('읽을 말씀을 불러오는 중...'),
        ),
      );
    }

    // 데이터가 없으면 빈 카드 표시
    if (title.isEmpty && videoUrl.isEmpty) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          title: const Text('해당 날짜에 읽을 말씀이 없습니다.'),
          subtitle: const Text('설정 화면에서 성경 읽기 시작일을 확인해주세요.'),
        ),
      );
    }

    final displayTitle = videoUrl; // p_title
    final displaySubtitle = title; // p_seq||'회차'
    final watchUrl = _currentBibleUrl ?? '';

    // watchUrl이 비어있으면 클릭 불가능한 상태로 표시
    final bool canNavigate = watchUrl.isNotEmpty && watchUrl.trim().isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () =>
                _navigateToWatchScreen(context, watchUrl, displayTitle),
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: canNavigate
                    ? Colors.deepPurple.shade100
                    : Colors.grey.shade300,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
              child: Icon(
                Icons.play_circle_outline,
                size: 30,
                color: canNavigate ? Colors.deepPurple : Colors.grey,
              ),
            ),
          ),
        ),
        title: GestureDetector(
          onTap: canNavigate
              ? () => _navigateToWatchScreen(context, watchUrl, displayTitle)
              : null,
          child: Text(
            displayTitle,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        subtitle: GestureDetector(
          onTap: canNavigate
              ? () => _navigateToWatchScreen(context, watchUrl, displayTitle)
              : null,
          child: Text(displaySubtitle),
        ),
        trailing: Switch(
          value: _watchItemStates[displayTitle] ?? false,
          onChanged: (value) async {
            if (!mounted) return;

            setState(() {
              _watchItemStates[displayTitle] = value;
            });

            final user = FirebaseAuth.instance.currentUser;
            if (user == null) {
              if (mounted) {
                setState(() {
                  _watchItemStates[displayTitle] = !value;
                });
              }
              return;
            }

            // Firestore에 읽기 상태 저장
            final scaffoldContext = context;
            try {
              final dateStr = _formatDate(_selectedDay);

              // bible_reading 컬렉션의 complete_yn 업데이트 (필수)
              await _firestoreService.updateBibleReadingComplete(
                userId: user.uid,
                bibleYmd: dateStr,
                isComplete: value,
              );

              // 완료된 날짜 목록 및 캐시 업데이트
              if (value) {
                _completedDates.add(dateStr);
                _completedDatesCache.add(dateStr); // 캐시에도 추가

                // Switch가 true가 될 때 totalDays개 확인 및 1독 완료 처리
                await _checkCompleteReading(user.uid);
              } else {
                _completedDates.remove(dateStr);
                _completedDatesCache.remove(dateStr); // 캐시에서도 제거
              }

              if (mounted) {
                setState(() {});
              }
            } catch (e) {
              // 에러 발생 시 상태 롤백
              if (mounted) {
                setState(() {
                  _watchItemStates[displayTitle] = !value;
                });

                // 사용자에게 오류 메시지 표시
                String errorMessage = '저장 중 오류가 발생했습니다.';
                if (e.toString().contains('문서를 찾을 수 없습니다')) {
                  errorMessage = '해당 날짜의 읽기 데이터를 찾을 수 없습니다. 설정 화면에서 다시 저장해주세요.';
                } else if (e.toString().contains('RESOURCE_EXHAUSTED') ||
                    e.toString().contains('Quota exceeded') ||
                    e.toString().contains('할당량') ||
                    e.toString().contains('quota')) {
                  errorMessage =
                      'Firestore 일일 쓰기 할당량(20,000)이 초과되었습니다.\n내일 다시 시도해주세요.';
                }

                if (!mounted) return;
                ScaffoldMessenger.of(scaffoldContext).showSnackBar(
                  SnackBar(
                    content: Text(
                      errorMessage,
                      style: const TextStyle(color: Colors.white),
                    ),
                    duration: const Duration(seconds: 5),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
        ),
      ),
    );
  }

  // 한줄묵상 다이얼로그 표시
  Future<void> _showMeditationDialog(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('로그인이 필요합니다.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final dateStr = _formatDate(_selectedDay);
    String? existingMeditation;

    // 기존 묵상 내용 불러오기
    try {
      existingMeditation = await _firestoreService.getMeditation(
        userId: user.uid,
        bibleYmd: dateStr,
      );
    } catch (e) {
      // 에러 발생 시 무시하고 계속 진행
    }

    final TextEditingController controller = TextEditingController(
      text: existingMeditation ?? '',
    );

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext dialogContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(dialogContext).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '한줄묵상',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  maxLines: 4,
                  minLines: 3,
                  decoration: const InputDecoration(
                    hintText: '오늘 읽은 말씀에 대한 묵상을 작성해보세요.',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(12),
                            ),
                          ),
                        ),
                        child: const Text('취소'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final meditationText = controller.text.trim();
                          if (meditationText.isEmpty) {
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                  content: Text('묵상을 입력해주세요.'),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                            }
                            return;
                          }

                          try {
                            await _firestoreService.saveMeditation(
                              userId: user.uid,
                              bibleYmd: dateStr,
                              meditationText: meditationText,
                            );

                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                              // 저장 후 화면 새로고침
                              if (mounted) {
                                setState(() {
                                  _currentMeditation = meditationText;
                                });
                              }
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                  content: Text('묵상이 저장되었습니다.'),
                                  backgroundColor: Colors.green,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          } catch (e) {
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                SnackBar(
                                  content: Text('저장 중 오류가 발생했습니다: $e'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.deepPurple,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(12),
                            ),
                          ),
                        ),
                        child: const Text('저장'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
