import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../services/firestore_service.dart';

class BibleRoomScreen extends StatefulWidget {
  const BibleRoomScreen({super.key});

  @override
  State<BibleRoomScreen> createState() => _BibleRoomScreenState();
}

class _BibleRoomScreenState extends State<BibleRoomScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  @override
  bool get wantKeepAlive => true;

  final FirestoreService _firestoreService = FirestoreService();
  bool _isLoading = true;
  Map<String, dynamic>? _userRoomData;
  String? _errorMessage;
  String? _roomName;
  final GlobalKey<_LeaderViewState> _leaderViewKey =
      GlobalKey<_LeaderViewState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserRoomData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  void refresh() {
    _loadUserRoomData();
  }

  Future<void> _loadUserRoomData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rooms = await _firestoreService.getBibleUserByUserId(
        userId: user.uid,
      );

      if (mounted) {
        setState(() {
          if (rooms.isNotEmpty) {
            final room = rooms.first;
            final roomId = room['room_id'] ?? room['team_id'] ?? '';
            _userRoomData = {
              'room_id': roomId,
              'manager_yn':
                  room['manager_yn'] ?? (room['role'] == 'leader' ? 'Y' : 'N'),
              'id': room['id'],
            };
            if (roomId.isNotEmpty) {
              _loadRoomName(roomId);
            }
          } else {
            _userRoomData = null;
            _roomName = null;
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = '데이터를 불러오는 중 오류가 발생했습니다.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadRoomName(String roomId) async {
    try {
      final roomData = await _firestoreService.getBibleRoomById(roomId: roomId);
      if (mounted) {
        if (roomData != null) {
          setState(() {
            _roomName = roomData['room_name']?.toString();
          });
        } else {
          // 방이 삭제된 경우 - 사용자 방 데이터 초기화
          setState(() {
            _userRoomData = null;
            _roomName = null;
          });
        }
      }
    } catch (e) {
      // 에러 발생 시에도 방이 삭제되었을 수 있으므로 확인
      if (mounted) {
        try {
          final roomData = await _firestoreService.getBibleRoomById(roomId: roomId);
          if (roomData == null) {
            setState(() {
              _userRoomData = null;
              _roomName = null;
            });
          }
        } catch (e2) {
          // 재확인 실패 시 무시
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_errorMessage != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _loadUserRoomData,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                ),
                child: const Text('다시 시도'),
              ),
            ],
          ),
        ),
      );
    }

    if (_userRoomData == null) {
      return _buildNoRoomView();
    }

    final managerYn = _userRoomData!['manager_yn'] as String;
    if (managerYn == 'Y') {
      return _buildLeaderView();
    } else {
      return _buildLeaderView();
    }
  }

  Widget _buildNoRoomView() {
    return Scaffold(
      body: SingleChildScrollView(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 60),
                Icon(Icons.group_add, size: 80, color: Colors.deepPurple[300]),
                const SizedBox(height: 32),
                const Text(
                  '성경방에 참가해보세요',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '방장이 되어 방을 만들거나\n방원으로 참가할 수 있습니다',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () {
                      _showCreateRoomDialog();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(12),
                        ),
                      ),
                      elevation: 2,
                    ),
                    child: const Text(
                      '방장(팀장) 되기',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: OutlinedButton(
                    onPressed: () {
                      _showJoinRoomDialog();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.deepPurple,
                      side: BorderSide(color: Colors.deepPurple, width: 2),
                      shape: RoundedRectangleBorder(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(12),
                        ),
                      ),
                    ),
                    child: const Text(
                      '방원(팀원) 되기',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeaderView() {
    return _LeaderView(
      key: _leaderViewKey,
      roomId: _userRoomData!['room_id'] as String,
      roomName: _roomName,
      firestoreService: _firestoreService,
      onRoomNameUpdated: (newRoomName) {
        setState(() {
          _roomName = newRoomName;
        });
      },
      onUserWithdrawn: () {
        _loadUserRoomData();
      },
    );
  }

  void refreshMembers() {
    if (_userRoomData != null && _leaderViewKey.currentState != null) {
      _leaderViewKey.currentState!.refreshMembers();
    }
  }

  void _showCreateRoomDialog() async {
    if (FirestoreService.bibleStartCache == 'N') {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('알림'),
            content: const Text(
              '설정을 먼저 진행해 주세요.',
              style: TextStyle(fontSize: 16),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('확인'),
              ),
            ],
          ),
        );
      }
      return;
    }

    final TextEditingController roomNameController = TextEditingController();

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '방이름 만들기',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: roomNameController,
                decoration: const InputDecoration(
                  hintText: '방이름을 입력하세요',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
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
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(roomNameController.text.trim()),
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
      ),
    );

    if (result != null && result.isNotEmpty) {
      try {
        final exists = await _firestoreService.checkRoomNameExists(
          roomName: result,
        );

        if (exists) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  '등록된 방이름이 있습니다. 다른 이름을 만드세요.',
                  style: TextStyle(color: Colors.white),
                ),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 2),
              ),
            );
          }
          return;
        }

        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          throw Exception('로그인이 필요합니다.');
        }

        final bibleStart = await _firestoreService.getBibleStart(
          userId: user.uid,
        );

        if (bibleStart == null) {
          throw Exception('성경 읽기 시작일이 설정되지 않았습니다.');
        }

        final typeId = bibleStart['type_id'] as String?;
        if (typeId == null || typeId.isEmpty) {
          throw Exception('type_id를 찾을 수 없습니다.');
        }

        final roomId = await _firestoreService.saveBibleRoom(
          roomName: result,
          userId: user.uid,
          typeId: typeId,
        );

        await _firestoreService.saveBibleUserAsLeader(
          roomId: roomId,
          userId: user.uid,
          typeId: typeId,
        );

        if (mounted) {
          _loadUserRoomData();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '방을 만들었습니다.\n방이름을 방원들에게 공유해 주세요.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('오류가 발생했습니다: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  Future<void> _showJoinRoomDialog() async {
    if (FirestoreService.bibleStartCache == 'N') {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('알림'),
            content: const Text(
              '설정을 먼저 진행해 주세요.',
              style: TextStyle(fontSize: 16),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('확인'),
              ),
            ],
          ),
        );
      }
      return;
    }

    final TextEditingController roomNameController = TextEditingController();
    String? errorMessage;
    bool isLoading = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.group_add, color: Colors.deepPurple, size: 28),
                    const SizedBox(width: 12),
                    const Text(
                      '방 참가하기',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: roomNameController,
                  decoration: InputDecoration(
                    labelText: '방 이름 입력',
                    hintText: '방 이름을 입력하세요',
                    prefixIcon: const Icon(Icons.vpn_key),
                    border: OutlineInputBorder(
                      borderRadius: const BorderRadius.all(Radius.circular(12)),
                    ),
                    filled: true,
                    fillColor: Colors.grey[50],
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) async {
                    if (!isLoading) {
                      await _joinRoom(
                        roomNameController.text.trim(),
                        setDialogState,
                        (msg) {
                          setDialogState(() {
                            errorMessage = msg;
                          });
                        },
                        (loading) {
                          setDialogState(() {
                            isLoading = loading;
                          });
                        },
                      );
                    }
                  },
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red[50],
                      borderRadius: const BorderRadius.all(Radius.circular(8)),
                      border: Border.all(color: Colors.red[200]!),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.red[700]),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            errorMessage!,
                            style: TextStyle(color: Colors.red[700]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isLoading
                            ? null
                            : () => Navigator.of(context).pop(),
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
                        onPressed: isLoading
                            ? null
                            : () async {
                                await _joinRoom(
                                  roomNameController.text.trim(),
                                  setDialogState,
                                  (msg) {
                                    setDialogState(() {
                                      errorMessage = msg;
                                    });
                                  },
                                  (loading) {
                                    setDialogState(() {
                                      isLoading = loading;
                                    });
                                  },
                                );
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
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Text('참가하기'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _joinRoom(
    String roomName,
    StateSetter setDialogState,
    Function(String?) setError,
    Function(bool) setLoading,
  ) async {
    if (roomName.isEmpty) {
      setError('방 이름을 입력해주세요.');
      return;
    }

    setLoading(true);
    setError(null);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        setError('로그인이 필요합니다.');
        setLoading(false);
        return;
      }

      final roomId = await _firestoreService.getBibleRoomIdByRoomName(
        roomName: roomName,
      );

      if (roomId == null) {
        setError('방을 찾을 수 없습니다. 방 이름을 확인해주세요.');
        setLoading(false);
        return;
      }

      final roomData = await _firestoreService.getBibleRoomById(roomId: roomId);
      if (roomData == null) {
        setError('방 정보를 불러올 수 없습니다.');
        setLoading(false);
        return;
      }

      final typeId = roomData['type_id'] as String?;
      if (typeId == null || typeId.isEmpty) {
        setError('방 정보가 올바르지 않습니다.');
        setLoading(false);
        return;
      }

      final existingUsers = await _firestoreService.getBibleUserByUserId(
        userId: user.uid,
      );

      for (var existingUser in existingUsers) {
        final existingRoomId =
            existingUser['room_id'] ?? existingUser['team_id'] ?? '';
        if (existingRoomId == roomId) {
          setError('이미 참가한 방입니다.');
          setLoading(false);
          return;
        }
      }

      await _firestoreService.saveBibleUserAsMember(
        roomId: roomId,
        userId: user.uid,
        typeId: typeId,
      );

      if (mounted) {
        Navigator.of(context).pop();
        await _loadUserRoomData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '방에 참가했습니다.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      setError('방 참가 중 오류가 발생했습니다: ${e.toString()}');
      setLoading(false);
    }
  }
}

class _LeaderView extends StatefulWidget {
  final String roomId;
  final String? roomName;
  final FirestoreService firestoreService;
  final ValueChanged<String> onRoomNameUpdated;
  final VoidCallback? onUserWithdrawn;

  _LeaderView({
    super.key,
    required this.roomId,
    this.roomName,
    required this.firestoreService,
    required this.onRoomNameUpdated,
    this.onUserWithdrawn,
  });

  @override
  State<_LeaderView> createState() => _LeaderViewState();
}

class _LeaderViewState extends State<_LeaderView> {
  DateTime _selectedDate = DateTime.now();
  List<Map<String, dynamic>> _members = [];
  bool _isLoading = true;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  bool _isManager = false;

  @override
  void initState() {
    super.initState();
    _checkRoomAndLoadMembers();
  }

  Future<void> _checkRoomAndLoadMembers() async {
    // 방이 존재하는지 먼저 확인
    try {
      final roomData = await widget.firestoreService.getBibleRoomById(
        roomId: widget.roomId,
      );
      
      // 방이 삭제된 경우 상위 화면에 알림
      if (roomData == null) {
        if (mounted) {
          widget.onUserWithdrawn?.call();
        }
        return;
      }
    } catch (e) {
      // 에러 발생 시에도 상위 화면에 알림
      if (mounted) {
        widget.onUserWithdrawn?.call();
      }
      return;
    }
    
    // 방이 존재하면 멤버 로드
    _loadMembers();
  }

  void refreshMembers() {
    _loadMembers(showLoading: true);
  }

  Future<void> _loadMembers({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      // 먼저 방이 존재하는지 확인
      final roomData = await widget.firestoreService.getBibleRoomById(
        roomId: widget.roomId,
      );
      
      // 방이 삭제된 경우 상위 화면에 알림
      if (roomData == null) {
        if (mounted) {
          widget.onUserWithdrawn?.call();
        }
        return;
      }

      final bibleUsers = await widget.firestoreService.getBibleUserByRoomId(
        roomId: widget.roomId,
      );

      final members = <Map<String, dynamic>>[];
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

      final userIds = bibleUsers
          .map((bibleUser) => bibleUser['user_id'] as String? ?? '')
          .where((userId) => userId.isNotEmpty)
          .toList();

      final futures = await Future.wait([
        widget.firestoreService.getUsersByIds(userIds: userIds),
        widget.firestoreService.getBibleReadingByDateBatch(
          userIds: userIds,
          bibleYmd: dateStr,
        ),
        widget.firestoreService.getCompleteReadingCountBatch(userIds: userIds),
      ]);

      final usersMap = futures[0] as Map<String, Map<String, dynamic>>;
      final readingMap = futures[1] as Map<String, Map<String, dynamic>>;
      final countMap = futures[2] as Map<String, int>;

      for (var bibleUser in bibleUsers) {
        final userId = bibleUser['user_id'] as String? ?? '';
        if (userId.isEmpty) continue;

        final managerYn = bibleUser['manager_yn'] as String? ?? 'N';
        final user = usersMap[userId];
        final readingData = readingMap[userId];
        final readCount = countMap[userId] ?? 0;

        final displayName =
            user?['displayname'] as String? ??
            user?['displayName'] as String? ??
            '';
        final completeYn = readingData?['complete_yn'] as String? ?? 'N';

        members.add({
          'bible_user_id': bibleUser['id'],
          'user_id': userId,
          'displayname': displayName,
          'manager_yn': managerYn,
          'complete_yn': completeYn,
          'read_count': readCount,
        });
      }

      members.sort((a, b) {
        final aIsManager = a['manager_yn'] == 'Y';
        final bIsManager = b['manager_yn'] == 'Y';
        final aIsCurrentUser = a['user_id'] == _currentUserId;
        final bIsCurrentUser = b['user_id'] == _currentUserId;

        int aPriority = 3;
        int bPriority = 3;

        if (aIsManager) {
          aPriority = 1;
        } else if (aIsCurrentUser) {
          aPriority = 2;
        }

        if (bIsManager) {
          bPriority = 1;
        } else if (bIsCurrentUser) {
          bPriority = 2;
        }

        if (aPriority != bPriority) {
          return aPriority.compareTo(bPriority);
        }

        final aName = (a['displayname'] as String? ?? '').toLowerCase();
        final bName = (b['displayname'] as String? ?? '').toLowerCase();
        return aName.compareTo(bName);
      });

      bool isManager = false;
      for (var member in members) {
        if (member['user_id'] == _currentUserId) {
          isManager = member['manager_yn'] == 'Y';
          break;
        }
      }

      if (mounted) {
        setState(() {
          _members = members;
          _isLoading = false;
          _isManager = isManager;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _onDateChanged(DateTime newDate) async {
    if (_selectedDate.year == newDate.year &&
        _selectedDate.month == newDate.month &&
        _selectedDate.day == newDate.day) {
      return;
    }

    _selectedDate = newDate;
    await _loadMembers(showLoading: true);
  }

  Future<void> _showEditRoomNameDialog() async {
    final TextEditingController controller = TextEditingController(
      text: widget.roomName ?? '',
    );

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '방이름 수정',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  hintText: '방이름을 입력하세요',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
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
                      onPressed: () =>
                          Navigator.of(context).pop(controller.text.trim()),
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
      ),
    );

    if (result != null && result.isNotEmpty && result != widget.roomName) {
      try {
        await widget.firestoreService.updateBibleRoomName(
          roomId: widget.roomId,
          roomName: result,
        );
        widget.onRoomNameUpdated(result);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '방이름이 수정되었습니다.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('오류가 발생했습니다: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  Future<void> _showDeleteRoomDialog() async {
    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (currentUserId.isEmpty) {
        throw Exception('로그인된 사용자가 없습니다.');
      }

      final bibleStart = await widget.firestoreService.getBibleStart(
        userId: currentUserId,
      );

      if (bibleStart == null) {
        throw Exception('성경 읽기 시작일이 설정되지 않았습니다.');
      }

      final typeId = bibleStart['type_id'] as String?;
      if (typeId == null || typeId.isEmpty) {
        throw Exception('type_id를 찾을 수 없습니다.');
      }

      final memberCount = await widget.firestoreService
          .countBibleUsersByTypeIdExcludingUser(
            roomId: widget.roomId,
            userId: currentUserId,
          );

      String message;
      if (memberCount > 0) {
        message = '방원이 있습니다. 방을 없애면 방원들이 모두 탈퇴가 됩니다. 계속 진행하실건가요';
      } else {
        message = '방을 없애겠습니다.';
      }

      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('방 없애기'),
          content: Text(message, style: const TextStyle(fontSize: 16)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('방 없애기'),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
            ),
          ],
        ),
      );

      if (result == true) {
        await widget.firestoreService.deleteBibleUsersByTypeId(
          typeId: typeId,
          roomId: widget.roomId,
        );
        await widget.firestoreService.deleteBibleRoomsByTypeId(
          typeId: typeId,
          userId: currentUserId,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('방을 없앴습니다.'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
          widget.onUserWithdrawn?.call();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('오류가 발생했습니다: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _showChangeManagerDialog() async {
    final nonManagerMembers = _members
        .where((member) => member['manager_yn'] != 'Y')
        .toList();

    if (nonManagerMembers.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('방장으로 변경할 방원이 없습니다.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    String? selectedUserId;
    String? selectedBibleUserId;
    String? selectedDisplayName;

    final result = await showDialog<Map<String, String?>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('방장 바꾸기'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('새로운 방장을 선택하세요.', style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 2),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: nonManagerMembers.length,
                      itemBuilder: (context, index) {
                        final member = nonManagerMembers[index];
                        final userId = member['user_id'] as String;
                        final displayName =
                            member['displayname'] as String? ?? '';
                        final isSelected = selectedUserId == userId;

                        return RadioListTile<String>(
                          title: Text(displayName),
                          value: userId,
                          groupValue: selectedUserId,
                          onChanged: (value) {
                            setDialogState(() {
                              selectedUserId = value;
                              selectedBibleUserId =
                                  member['bible_user_id'] as String?;
                              selectedDisplayName = displayName;
                            });
                          },
                          selected: isSelected,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(null),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: selectedUserId == null
                    ? null
                    : () => Navigator.of(context).pop({
                        'userId': selectedUserId,
                        'bibleUserId': selectedBibleUserId,
                        'displayName': selectedDisplayName,
                      }),
                child: const Text('변경'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null &&
        result['userId'] != null &&
        result['bibleUserId'] != null) {
      selectedUserId = result['userId'];
      selectedBibleUserId = result['bibleUserId'];
      selectedDisplayName = result['displayName'];
      try {
        final currentBibleUsers = await widget.firestoreService
            .getBibleUserByRoomId(roomId: widget.roomId);

        String? currentManagerBibleUserId;
        String? currentManagerUserId;
        String? typeId;
        for (var bibleUser in currentBibleUsers) {
          final managerYn = bibleUser['manager_yn'] as String? ?? 'N';
          if (managerYn == 'Y') {
            currentManagerBibleUserId = bibleUser['id'] as String?;
            currentManagerUserId = bibleUser['user_id'] as String?;
            typeId = bibleUser['type_id'] as String?;
            break;
          }
        }

        if (currentManagerBibleUserId != null) {
          await widget.firestoreService.updateBibleUserManager(
            bibleUserId: currentManagerBibleUserId,
            managerYn: 'N',
          );
        }

        await widget.firestoreService.updateBibleUserManager(
          bibleUserId: selectedBibleUserId!,
          managerYn: 'Y',
        );

        if (currentManagerUserId != null &&
            selectedUserId != null &&
            typeId != null) {
          await widget.firestoreService.updateBibleRoomUserId(
            oldUserId: currentManagerUserId,
            newUserId: selectedUserId!,
            typeId: typeId,
          );
        }

        if (mounted) {
          await _loadMembers();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${selectedDisplayName ?? '선택한 사용자'}님이 새로운 방장이 되었습니다.',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('오류가 발생했습니다: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  Future<void> _showWithdrawDialog(String userId, String displayName) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('방 나가기'),
        content: const Text('정말 방을 나가시겠습니까?', style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('방 나가기'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
        final isCurrentUser = userId == currentUserId;

        String? managerYn;
        if (isCurrentUser) {
          final bibleUsers = await widget.firestoreService.getBibleUserByUserId(
            userId: userId,
          );
          if (bibleUsers.isNotEmpty) {
            managerYn = bibleUsers.first['manager_yn'] as String? ?? 'N';
          }
        }

        await widget.firestoreService.deleteBibleUser(userId: userId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '방을 나가셨습니다.',
                style: TextStyle(color: Colors.white),
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );

          if (isCurrentUser) {
            if (managerYn == 'Y') {
              Navigator.of(context).pop();
            } else {
              widget.onUserWithdrawn?.call();
            }
          } else {
            await _loadMembers();
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('오류가 발생했습니다: ${e.toString()}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '방이름 : ${widget.roomName ?? ''}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_isManager) ...[
                      IconButton(
                        icon: const Icon(Icons.edit),
                        onPressed: _showEditRoomNameDialog,
                      ),
                      const SizedBox(width: 4),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: (value) {
                          if (value == 'delete_room') {
                            _showDeleteRoomDialog();
                          } else if (value == 'change_manager') {
                            _showChangeManagerDialog();
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'change_manager',
                            child: Text('방장 바꾸기'),
                          ),
                          const PopupMenuItem(
                            value: 'delete_room',
                            child: Text('방 없애기'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () {
                        _onDateChanged(
                          _selectedDate.subtract(const Duration(days: 1)),
                        );
                      },
                    ),
                    GestureDetector(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2030),
                          locale: const Locale('ko', 'KR'),
                        );
                        if (picked != null) {
                          _onDateChanged(picked);
                        }
                      },
                      child: Text(
                        DateFormat('yyyy년 M월 d일').format(_selectedDate),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () {
                        _onDateChanged(
                          _selectedDate.add(const Duration(days: 1)),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const SizedBox(width: 20),
                    const SizedBox(width: 20),
                    const Expanded(
                      child: Text(
                        '방원',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Expanded(child: SizedBox()),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          const SizedBox(
                            width: 60,
                            child: Text(
                              '읽은일 수',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                          //  const SizedBox(width: 4),
                          const SizedBox(width: 20),
                        ],
                      ),
                    ),
                  ],
                ),
                // const SizedBox(height: 1),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Scrollbar(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey[300]!),
                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                  ),
                  child: RepaintBoundary(
                    child: _isLoading
                        ? const Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        : ListView.builder(
                            key: ValueKey(_selectedDate.toString()),
                            itemCount: _members.length,
                            itemBuilder: (context, index) {
                              final member = _members[index];
                              final isManager = member['manager_yn'] == 'Y';
                              final isCurrentUser =
                                  member['user_id'] == _currentUserId;
                              final completeYn =
                                  member['complete_yn'] as String? ?? 'N';
                              final isComplete = completeYn == 'Y';

                              return RepaintBoundary(
                                child: Container(
                                  padding: const EdgeInsets.only(
                                    left: 8,
                                    right: 8,
                                    top: 4,
                                    bottom: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        child: isManager
                                            ? const Text(
                                                '★',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: Colors.black,
                                                ),
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          member['displayname'] as String? ??
                                              '',
                                          style: const TextStyle(fontSize: 16),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Expanded(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isComplete
                                                    ? Colors.green
                                                    : Colors.grey,
                                                borderRadius:
                                                    const BorderRadius.all(
                                                      Radius.circular(4),
                                                    ),
                                              ),
                                              child: const Text(
                                                '읽음',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: Colors.white,
                                                ),
                                                softWrap: false,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isComplete
                                                    ? Colors.grey
                                                    : Colors.red,
                                                borderRadius:
                                                    const BorderRadius.all(
                                                      Radius.circular(4),
                                                    ),
                                              ),
                                              child: const Text(
                                                '안읽음',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: Colors.white,
                                                ),
                                                softWrap: false,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            SizedBox(
                                              width: 50,
                                              child: Text(
                                                '${member['read_count'] ?? 0}',
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                ),
                                                textAlign: TextAlign.right,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            SizedBox(
                                              width: 24,
                                              child:
                                                  (_isManager
                                                      ? !isManager
                                                      : isCurrentUser)
                                                  ? PopupMenuButton<String>(
                                                      icon: const Icon(
                                                        Icons.more_vert,
                                                        size: 20,
                                                      ),
                                                      padding: EdgeInsets.zero,
                                                      constraints:
                                                          const BoxConstraints(),
                                                      onSelected: (value) {
                                                        if (value ==
                                                            'withdraw') {
                                                          _showWithdrawDialog(
                                                            member['user_id']
                                                                as String,
                                                            member['displayname']
                                                                    as String? ??
                                                                '',
                                                          );
                                                        }
                                                      },
                                                      itemBuilder: (context) =>
                                                          [
                                                            const PopupMenuItem(
                                                              value: 'withdraw',
                                                              child: Text(
                                                                '방 나가기',
                                                              ),
                                                            ),
                                                          ],
                                                    )
                                                  : null,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
