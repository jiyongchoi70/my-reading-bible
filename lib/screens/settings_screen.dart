import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firestore_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import 'user_profile_screen.dart';

// 로딩 다이얼로그 위젯 (진행율 표시)
class _LoadingDialog extends StatefulWidget {
  final Future<void> Function({
    required Function(double progress, String text) onProgress,
  })
  onSave;

  const _LoadingDialog({required this.onSave});

  @override
  State<_LoadingDialog> createState() => _LoadingDialogState();
}

class _LoadingDialogState extends State<_LoadingDialog> {
  double _progress = 0.0;
  bool _isStarted = false;

  @override
  void initState() {
    super.initState();
    // 위젯이 생성된 후 저장 시작
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isStarted && mounted) {
        _isStarted = true;
        widget
            .onSave(
              onProgress: (progress, text) {
                if (mounted) {
                  setState(() {
                    _progress = progress;
                  });
                }
              },
            )
            .then((_) {
              // 저장 완료 후 로딩 다이얼로그 닫기
              if (mounted) {
                Navigator.of(context).pop();
              }
            })
            .catchError((e) {
              // 에러 발생 시 로딩 다이얼로그 닫기
              if (mounted) {
                Navigator.of(context).pop();
              }
            });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('진행률', style: const TextStyle(fontSize: 14, color: Colors.grey)),
          const SizedBox(height: 20),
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
            style: const TextStyle(fontSize: 14, color: Colors.blue),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final bool? showCompleteReadingSnackBar;

  const SettingsScreen({super.key, this.showCompleteReadingSnackBar = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with AutomaticKeepAliveClientMixin {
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
  bool _notificationsEnabled = false;
  TimeOfDay? _notificationTime; // 알림 시간 저장
  bool _captionsEnabled = false; // 자막 표시 여부

  @override
  bool get wantKeepAlive => true; // 상태 유지

  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  DateTime _startDate = DateTime.now();
  String? _selectedTypeId;
  List<Map<String, dynamic>> _bibleTypes = [];
  Map<String, int> _bibleHistory = {}; // type_id -> complete_reading 매핑

  @override
  void initState() {
    super.initState();
    // 화면을 먼저 표시하기 위해 다음 프레임에서 데이터 로드 시작
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadBibleStartData(); // 백그라운드에서 데이터 로드
        _loadCaptionSettings(); // 백그라운드에서 자막 설정 로드
      }
    });
  }

  // 자막 설정 불러오기
  Future<void> _loadCaptionSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _captionsEnabled =
            prefs.getBool('captions_enabled') ?? false; // 기본값은 false
      });
    } catch (e) {
      // 에러 발생 시 기본값 사용
    }
  }

  // 자막 설정 저장
  Future<void> _saveCaptionSettings(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('captions_enabled', enabled);
    } catch (e) {
      // 에러 무시
    }
  }

  // 성경 읽기 시작일 및 분류 데이터 불러오기 (화면을 먼저 표시하고 백그라운드에서 로드)
  void _loadBibleStartData() {
    // 화면은 이미 표시되었고, 데이터는 백그라운드에서 비동기로 로드
    // await를 사용하지 않아서 화면이 블로킹되지 않음

    _loadBibleStartDataAsync();
  }

  // 실제 데이터 로드 작업 (비동기)
  Future<void> _loadBibleStartDataAsync() async {
    try {
      final user = _authService.currentUser;
      if (user == null || user.uid.isEmpty) {
        // 사용자가 없으면 기본값만 설정
        final bibleTypes = await _firestoreService
            .getBibleTypesList()
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () {
                print('getBibleTypesList 타임아웃 발생 (사용자 없음)');
                return <Map<String, dynamic>>[];
              },
            )
            .catchError((e) {
              print('getBibleTypesList 에러 (사용자 없음): $e');
              return <Map<String, dynamic>>[];
            });

        if (mounted) {
          setState(() {
            _bibleTypes = bibleTypes;
            _startDate = DateTime.now();
            // bible_type 리스트를 type_id로 정렬 (가장 작은 숫자부터)
            if (_bibleTypes.isNotEmpty) {
              _bibleTypes.sort((a, b) {
                final aId =
                    int.tryParse(a['TYPE_ID']?.toString() ?? '999') ?? 999;
                final bId =
                    int.tryParse(b['TYPE_ID']?.toString() ?? '999') ?? 999;
                return aId.compareTo(bId);
              });
              _selectedTypeId = _bibleTypes.first['TYPE_ID']?.toString();
            }
          });
        }
        return;
      }

      // 성경 종류 목록, bible_history, bible_start를 병렬로 로드 (더 빠름)
      final results = await Future.wait([
        _firestoreService
            .getBibleTypesList()
            .timeout(
              const Duration(seconds: 6), // 타임아웃 3초 -> 6초로 증가
              onTimeout: () {
                print('getBibleTypesList 타임아웃 발생');
                return <Map<String, dynamic>>[];
              },
            )
            .catchError((e, stackTrace) {
              print('getBibleTypesList 에러: $e');
              print('스택 트레이스: $stackTrace');
              return <Map<String, dynamic>>[];
            }),
        _firestoreService
            .getBibleHistory(userId: user.uid)
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () => <String, int>{},
            )
            .catchError((e) => <String, int>{}),
        _firestoreService
            .getBibleStart(userId: user.uid)
            .timeout(const Duration(seconds: 2), onTimeout: () => null)
            .catchError((e) => null),
      ]);

      if (!mounted) return;

      final bibleTypes = results[0] as List<Map<String, dynamic>>;
      final bibleHistory = results[1] as Map<String, int>;
      final bibleStart = results[2] as Map<String, dynamic>?;

      // 성경 종류 목록이 비어있으면 에러 메시지 출력
      if (bibleTypes.isEmpty) {
        print('경고: 성경읽기 분류(bible_type) 데이터를 가져올 수 없습니다.');
        print('Firestore의 bible_type 컬렉션에 데이터가 있는지 확인해주세요.');
        // 사용자에게도 알림 표시 (선택사항)
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '성경읽기 분류를 불러올 수 없습니다. 네트워크 연결을 확인해주세요.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 3),
            ),
          );
        }
      }

      // bible_type 리스트는 이미 getBibleTypesList에서 정렬됨 (중복 정렬 제거)

      DateTime startDate = DateTime.now();
      String? selectedTypeId;

      if (bibleStart != null) {
        // 시작일 설정
        final startYmd = bibleStart['start_ymd'] as String?;
        if (startYmd != null) {
          final dateParts = startYmd.split('-');
          if (dateParts.length == 3) {
            startDate = DateTime(
              int.parse(dateParts[0]),
              int.parse(dateParts[1]),
              int.parse(dateParts[2]),
            );
          }
        }

        // 선택된 type_id 설정
        final bibleStartTypeId = bibleStart['type_id'] as String?;

        // bible_start의 type_id가 bible_type 컬렉션에 존재하는지 확인
        if (bibleStartTypeId != null && bibleTypes.isNotEmpty) {
          final typeExists = bibleTypes.any(
            (type) => type['TYPE_ID']?.toString() == bibleStartTypeId,
          );

          if (typeExists) {
            selectedTypeId = bibleStartTypeId;
          } else {
            selectedTypeId = bibleTypes.first['TYPE_ID']?.toString();
          }
        } else {
          if (bibleTypes.isNotEmpty) {
            selectedTypeId = bibleTypes.first['TYPE_ID']?.toString();
          }
        }
      } else {
        // 값이 없으면 기본값 설정
        startDate = DateTime.now();
        if (bibleTypes.isNotEmpty) {
          selectedTypeId = bibleTypes.first['TYPE_ID']?.toString();
        }
      }

      if (!mounted) return;

      // UI 업데이트
      if (mounted) {
        setState(() {
          _bibleTypes = bibleTypes;
          _bibleHistory = bibleHistory;
          _startDate = startDate;
          _selectedTypeId = selectedTypeId;
        });
      }

      // 알림 설정 불러오기 (별도로 실행하여 UI 업데이트를 블로킹하지 않음)
      _loadNotificationSettings(user.uid);
    } catch (e) {
      // 에러 발생 시에도 기본값 설정
      if (mounted) {
        setState(() {
          _startDate = DateTime.now();
          if (_bibleTypes.isNotEmpty) {
            _bibleTypes.sort((a, b) {
              final aId =
                  int.tryParse(a['TYPE_ID']?.toString() ?? '999') ?? 999;
              final bId =
                  int.tryParse(b['TYPE_ID']?.toString() ?? '999') ?? 999;
              return aId.compareTo(bId);
            });
            _selectedTypeId = _bibleTypes.first['TYPE_ID']?.toString();
          }
        });
      }
    }
  }

  // 알림 설정 불러오기
  Future<void> _loadNotificationSettings(String userId) async {
    try {
      final notificationData = await _firestoreService.getNotificationTime(
        userId: userId,
      );

      if (notificationData != null) {
        final hour = notificationData['hour'] as int?;
        final minute = notificationData['minute'] as int?;
        final enabled = notificationData['enabled'] as bool?;

        if (hour != null && minute != null) {
          setState(() {
            _notificationTime = TimeOfDay(hour: hour, minute: minute);
            _notificationsEnabled = enabled ?? false;
            // 원래 값도 업데이트
          });
        }
      }
    } catch (e) {}
  }

  // 날짜 선택 다이얼로그 열기 (public 메서드 - 외부에서 호출 가능)
  void selectStartDate() {
    _selectStartDate();
  }

  // 날짜 선택 다이얼로그 (드롭다운으로 년도, 월, 일 선택)
  Future<void> _selectStartDate() async {
    int selectedYear = _startDate.year;
    int selectedMonth = _startDate.month;
    int selectedDay = _startDate.day;

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            // 선택된 년도와 월에 따른 일수 계산
            int daysInMonth = DateTime(selectedYear, selectedMonth + 1, 0).day;
            final List<int> days = List.generate(
              daysInMonth,
              (index) => index + 1,
            );

            // 선택된 일이 해당 월의 일수를 초과하면 조정
            if (selectedDay > daysInMonth) {
              selectedDay = daysInMonth;
            }

            return AlertDialog(
              title: const Text('시작일 선택'),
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
                                  // 일수 재계산
                                  daysInMonth = DateTime(
                                    selectedYear,
                                    selectedMonth + 1,
                                    0,
                                  ).day;
                                  if (selectedDay > daysInMonth) {
                                    selectedDay = daysInMonth;
                                  }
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
                                  // 일수 재계산
                                  daysInMonth = DateTime(
                                    selectedYear,
                                    selectedMonth + 1,
                                    0,
                                  ).day;
                                  if (selectedDay > daysInMonth) {
                                    selectedDay = daysInMonth;
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 일 선택
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        const Text('일: ', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButton<int>(
                            value: selectedDay,
                            isExpanded: true,
                            items: days.map((day) {
                              return DropdownMenuItem<int>(
                                value: day,
                                child: Text('$day일'),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setDialogState(() {
                                  selectedDay = value;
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
                  onPressed: () async {
                    final newDate = DateTime(
                      selectedYear,
                      selectedMonth,
                      selectedDay,
                    );
                    if (newDate != _startDate) {
                      setState(() {
                        _startDate = newDate;
                      });
                    }

                    // 날짜 선택 다이얼로그 닫기
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }

                    // 전체 화면 로딩 다이얼로그 표시 (진행율 포함)
                    if (context.mounted) {
                      showDialog(
                        context: context,
                        barrierDismissible: false, // 외부 터치로 닫을 수 없음
                        builder: (BuildContext dialogContext) {
                          return _LoadingDialog(
                            onSave: _saveSettingsWithProgress,
                          );
                        },
                      );
                    }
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

    // 메시지 표시는 didChangeDependencies에서 처리 (화면이 활성화되었을 때만)

    // Scaffold와 AppBar 제거 - MainNavigationScreen에서 관리
    return Container(
      color: Colors.white, // 배경색 명시적으로 설정
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 16.0),
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            // 프로필 섹션
            InkWell(
              onTap: () async {
                // 사용자 프로필 화면으로 이동하고 결과 대기
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const UserProfileScreen(),
                  ),
                );
                // 돌아올 때 사용자 정보 다시 불러오기
                if (mounted) {
                  final user = _authService.currentUser;
                  if (user != null) {
                    await user.reload();
                  }
                  setState(() {});
                }
              },
              child: Container(
                padding: const EdgeInsets.all(20.0),
                decoration: const BoxDecoration(
                  color: Color(0xFFF3E5F5), // Colors.deepPurple.shade50 상수 값
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.deepPurple,
                      child: const Icon(
                        Icons.person,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _authService.currentUser?.displayName ?? '사용자',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _authService.currentUser?.email ??
                                'user@example.com',
                            style: const TextStyle(
                              color: Color(0xFF757575), // Colors.grey.shade600
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // 성경 읽기 시작일
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Text(
                '성경읽기 시작일',
                style: TextStyle(
                  color: Color(0xFF757575), // Colors.grey.shade600 상수 값
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            ListTile(
              title: Text(
                '${_startDate.year}년 ${_startDate.month}월 ${_startDate.day}일',
                style: const TextStyle(fontSize: 16),
              ),
              trailing: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: const Icon(Icons.calendar_month),
              ),
              contentPadding: const EdgeInsets.only(
                left: 24,
                right: 16,
                top: 0,
                bottom: 0,
              ),
              onTap: _selectStartDate,
            ),

            const Divider(),

            // 성경 읽기 분류
            _buildSectionHeader('성경읽기 분류'),
            // 화면을 먼저 표시하고 데이터는 백그라운드에서 로드
            ..._bibleTypes.map((type) {
              final typeId = type['TYPE_ID']?.toString() ?? '';
              final title = type['TITLE']?.toString() ?? '';

              return ListTile(
                leading: Radio<String>(
                  value: typeId,
                  // ignore: deprecated_member_use
                  groupValue: _selectedTypeId,
                  // ignore: deprecated_member_use
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedTypeId = value;
                      });
                      // 저장 버튼을 클릭해야만 저장됨
                    }
                  },
                ),
                title: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16),
                ),
                trailing: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '${_getReadingCount(typeId)}독 완료',
                    style: const TextStyle(fontSize: 16, color: Colors.red),
                  ),
                ),
                contentPadding: const EdgeInsets.only(left: 24, right: 16),
                onTap: () {
                  if (_selectedTypeId != typeId) {
                    setState(() {
                      _selectedTypeId = typeId;
                    });
                    // 저장 버튼을 클릭해야만 저장됨
                  }
                },
              );
            }),

            const Divider(),

            // 저장/취소 버튼 (숨김 처리)
            // Padding(
            //   padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            //   child: Row(
            //     children: [
            //       Expanded(
            //         child: OutlinedButton(
            //           onPressed: _cancelSettings,
            //           style: OutlinedButton.styleFrom(
            //             padding: const EdgeInsets.symmetric(vertical: 16),
            //             side: BorderSide(color: Colors.grey.shade400),
            //           ),
            //           child: const Text(
            //             '취소',
            //             style: TextStyle(fontSize: 16),
            //           ),
            //         ),
            //       ),
            //       const SizedBox(width: 12),
            //       Expanded(
            //         child: ElevatedButton(
            //           onPressed: () {
            //             _saveSettings();
            //           },
            //           style: ElevatedButton.styleFrom(
            //             padding: const EdgeInsets.symmetric(vertical: 16),
            //             backgroundColor: Colors.deepPurple,
            //             foregroundColor: Colors.white,
            //           ),
            //           child: const Text(
            //             '저장',
            //             style: TextStyle(fontSize: 16),
            //           ),
            //         ),
            //       ),
            //     ],
            //   ),
            // ),

            // const Divider(),

            // 알림 설정
            _buildSectionHeader('알림 설정'),
            SwitchListTile(
              title: const Text('알림 받기'),
              subtitle: Text(
                _notificationTime != null
                    ? '${_notificationTime!.hour.toString().padLeft(2, '0')}:${_notificationTime!.minute.toString().padLeft(2, '0')}에 알림'
                    : '시간 설정 후 사용 가능',
              ),
              value: _notificationsEnabled,
              activeColor: Colors.white,
              activeTrackColor: Colors.deepPurple,
              onChanged: (value) async {
                if (value) {
                  // true로 설정할 때 시간 선택 다이얼로그 표시
                  final selectedTime = await _showTimePickerDialog();
                  if (selectedTime != null) {
                    setState(() {
                      _notificationTime = selectedTime;
                      _notificationsEnabled = true;
                    });
                    // 알림 시간 저장 및 스케줄링
                    await _saveNotificationTime(selectedTime);
                  } else {
                    // 시간을 선택하지 않으면 스위치를 false로 유지
                    setState(() {
                      _notificationsEnabled = false;
                    });
                  }
                } else {
                  // false로 설정할 때 알림 취소
                  setState(() {
                    _notificationsEnabled = false;
                    _notificationTime = null; // 알림 시간 null 처리
                  });
                  await _cancelNotification();
                }
              },
              secondary: const Icon(Icons.notifications),
            ),

            const Divider(),

            // 영상 설정
            _buildSectionHeader('영상 설정'),
            SwitchListTile(
              title: const Text('자막 표시'),
              subtitle: const Text('유튜브 영상 재생 시 자막을 표시합니다'),
              value: _captionsEnabled,
              activeColor: Colors.white,
              activeTrackColor: Colors.deepPurple,
              onChanged: (value) async {
                setState(() {
                  _captionsEnabled = value;
                });
                await _saveCaptionSettings(value);
              },
              secondary: const Icon(Icons.closed_caption),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF757575), // Colors.grey.shade600 상수 값
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }

  // 읽기 횟수 계산 (bible_history에서 가져오기)
  // SELECT bh.type_id as p_type_id, bh.complete_reading p_cnt
  // FROM bible_history bh
  // WHERE bh.user_id = 로그인 ID
  // p_type_id의 값과 같은 type_id를 찾아서 p_cnt||' 독' 을 display
  // p_type_id가 없는 type_id는 "0 독"으로 표시
  String _getReadingCount(String typeId) {
    final count = _bibleHistory[typeId] ?? 0;
    return '$count';
  }

  // 설정 저장 (진행율 콜백 포함)
  Future<void> _saveSettingsWithProgress({
    required Function(double progress, String text) onProgress,
  }) async {
    try {
      final user = _authService.currentUser;
      if (user == null || user.uid.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('로그인이 필요합니다.', style: TextStyle(color: Colors.white)),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      // start_ymd를 YYYY-MM-DD 형식으로 변환
      final startYmd = DateFormat('yyyy-MM-dd').format(_startDate);

      // type_id 확인
      if (_selectedTypeId == null || _selectedTypeId!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '성경 읽기 분류를 선택해주세요.',
              style: TextStyle(color: Colors.white),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      // 0. bible_url 컬렉션에 데이터 insert (먼저 실행)
      onProgress(0.1, 'bible_url 데이터 준비 중...');
      try {
        await _firestoreService.importBibleUrlFromExcel();
      } catch (e) {
        // bible_url insert 실패해도 계속 진행
      }

      // 1. bible_reading 컬렉션에서 현재 로그인한 user_id와 같은 모든 문서 삭제
      onProgress(0.2, '기존 데이터 삭제 중...');
      await _firestoreService.deleteAllBibleReading(userId: user.uid);

      // 2. Firebase의 bible_start 컬렉션에 저장 (user_id를 기준으로 있으면 update, 없으면 insert)
      onProgress(0.4, '시작일 저장 중...');
      await _firestoreService.saveBibleStart(
        userId: user.uid,
        startYmd: startYmd,
        typeId: _selectedTypeId!,
      );

      // 3. bible_reading 컬렉션 처리
      //    - bible_url 컬렉션에 값이 있으면 bible_reading에 저장
      onProgress(0.6, '읽기 데이터 생성 중...');
      await _firestoreService.saveBibleReading(userId: user.uid);

      // 3. bible_history 다시 불러오기 (완독 횟수 업데이트)
      onProgress(0.8, '읽기 이력 불러오는 중...');
      _bibleHistory = await _firestoreService.getBibleHistory(userId: user.uid);

      // 4. 로컬 캐시 업데이트 (다음 앱 오픈 시 빠른 로딩을 위해)
      onProgress(0.9, '캐시 업데이트 중...');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('bible_start_exists_${user.uid}', true);

      onProgress(1.0, '완료!');

      // 전역 캐시 업데이트 'Y'로 설정하여  성경방 화면에서 방장(팀장), 방원(팀원) 등록이 가능하도록 변경함
      FirestoreService.setBibleStartCache('Y');

      // bible_type 컬렉션에서 total_days 조회하여 전역변수에 저장
      if (_selectedTypeId != null && _selectedTypeId!.isNotEmpty) {
        try {
          final bibleTypeDocs = await _firestoreService
              .getBibleTypeByTypeId(_selectedTypeId!)
              .timeout(
                const Duration(seconds: 3),
                onTimeout: () => <Map<String, dynamic>>[],
              )
              .catchError((e) => <Map<String, dynamic>>[]);

          if (bibleTypeDocs.isNotEmpty) {
            final bibleType = bibleTypeDocs.first;
            final totalDays = bibleType['total_days'];
            if (totalDays != null) {
              final totalDaysInt = totalDays is int
                  ? totalDays
                  : int.tryParse(totalDays.toString());
              if (totalDaysInt != null) {
                FirestoreService.setTotalDays(totalDaysInt);
              }
            }
          }
        } catch (e) {
          // 에러 발생 시 무시
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('설정이 저장되었습니다.', style: TextStyle(color: Colors.white)),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      String errorMessage = '저장 중 오류가 발생했습니다.';
      if (e.toString().contains('PERMISSION_DENIED')) {
        errorMessage = '저장 권한이 없습니다. 로그인 상태를 확인해주세요.';
      } else if (e.toString().contains('UNAVAILABLE') ||
          e.toString().contains('DEADLINE_EXCEEDED')) {
        errorMessage = '네트워크 오류가 발생했습니다. 인터넷 연결을 확인해주세요.';
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
      }
      rethrow;
    }
  }

  // 시간 선택 다이얼로그 표시
  Future<TimeOfDay?> _showTimePickerDialog() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _notificationTime ?? TimeOfDay.now(),
      helpText: '알림 시간 선택',
      cancelText: '취소',
      confirmText: '완료',
    );
    return picked;
  }

  // 알림 시간 저장 및 스케줄링
  Future<void> _saveNotificationTime(TimeOfDay time) async {
    try {
      final user = _authService.currentUser;
      if (user == null) {
        return;
      }

      // FCM 토큰 가져오기
      final notificationService = NotificationService();
      await notificationService.initialize();
      final fcmToken = await notificationService.getFCMToken();

      // FCM 토큰이 없으면 에러 표시
      if (fcmToken == null || fcmToken.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'FCM 토큰을 가져올 수 없습니다. 알림 권한을 확인해주세요.',
                style: TextStyle(color: Colors.white),
              ),
              duration: const Duration(seconds: 3),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Firestore에 알림 시간 및 FCM 토큰 저장
      try {
        await _firestoreService
            .saveNotificationTime(
              userId: user.uid,
              hour: time.hour,
              minute: time.minute,
              fcmToken: fcmToken,
            )
            .timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                throw TimeoutException(
                  'Firestore 저장 타임아웃',
                  const Duration(seconds: 5),
                );
              },
            );

        if (mounted) {
          await Future.delayed(const Duration(milliseconds: 100));
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '알림이 ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}에 설정되었습니다.',
                  style: const TextStyle(color: Colors.white),
                ),
                duration: const Duration(seconds: 2),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '알림 설정 저장 실패: $e',
                style: const TextStyle(color: Colors.white),
              ),
              duration: const Duration(seconds: 5),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '알림 설정 오류: $e',
              style: const TextStyle(color: Colors.white),
            ),
            duration: const Duration(seconds: 3),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // 알림 취소
  Future<void> _cancelNotification() async {
    try {
      final user = _authService.currentUser;
      if (user == null) {
        return;
      }

      // Firestore에서 알림 시간 삭제 (FCM 알림도 자동으로 중단됨)
      await _firestoreService.deleteNotificationTime(userId: user.uid);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '알림이 취소되었습니다.',
              style: TextStyle(color: Colors.white),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {}
  }

  // FCM만 사용하므로 로컬 알림 스케줄링 메서드 제거됨
  // 알림은 Cloud Functions에서 자동으로 전송됨
}
