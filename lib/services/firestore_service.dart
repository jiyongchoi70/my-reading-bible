import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:excel/excel.dart';
import 'dart:async';
import 'package:intl/intl.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static String? _bibleStartCache; // 'Y' 또는 'N'으로 저장
  static int? _totalDays; // bible_type의 total_days 저장

  static String? get bibleStartCache => _bibleStartCache;

  static void setBibleStartCache(String? value) {
    _bibleStartCache = value;
  }

  static void clearBibleStartCache() {
    _bibleStartCache = null;
  }

  static int? get totalDays => _totalDays;

  static void setTotalDays(int? value) {
    _totalDays = value;
  }

  static void clearTotalDays() {
    _totalDays = null;
  }

  // 설정 저장
  Future<void> saveSettings({
    required bool notificationsEnabled,
    required bool autoPlayEnabled,
    required String language,
    required double playbackSpeed,
  }) async {
    try {
      await _firestore.collection('settings').doc('user_settings').set({
        'notificationsEnabled': notificationsEnabled,
        'autoPlayEnabled': autoPlayEnabled,
        'language': language,
        'playbackSpeed': playbackSpeed,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      rethrow;
    }
  }

  // 설정 가져오기
  Future<Map<String, dynamic>?> getSettings() async {
    try {
      final doc = await _firestore
          .collection('settings')
          .doc('user_settings')
          .get();

      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // bible_type 컬렉션에서 TYPE_ID로 단일 문서 조회
  Future<List<Map<String, dynamic>>> getBibleTypeByTypeId(String typeId) async {
    try {
      final snapshot = await _firestore
          .collection('bible_type')
          .where('TYPE_ID', isEqualTo: typeId)
          .limit(1)
          .get()
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              throw TimeoutException('getBibleTypeByTypeId 시간 초과');
            },
          );

      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return data;
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // 성경 종류 가져오기
  Future<Map<String, dynamic>?> getBibleType(String typeId) async {
    try {
      final doc = await _firestore.collection('bible_type').doc(typeId).get();

      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // 모든 성경 종류 가져오기
  Stream<QuerySnapshot> getAllBibleTypes() {
    return _firestore.collection('bible_type').orderBy('TYPE_ID').snapshots();
  }

  // 성경 종류 목록 가져오기 (Future)
  Future<List<Map<String, dynamic>>> getBibleTypesList() async {
    try {
      // orderBy 없이 먼저 시도 (인덱스 문제 방지)
      QuerySnapshot snapshot;
      try {
        snapshot = await _firestore
            .collection('bible_type')
            .get()
            .timeout(
              const Duration(seconds: 5), // 타임아웃 3초 -> 5초로 증가
              onTimeout: () {
                // [최적화] 타임아웃 시 예외 발생하여 빠른 실패 처리
                // 원복 시: 빈 배열 반환하도록 변경 가능
                // 예: return <QuerySnapshot>[]; 또는 빈 리스트 반환
                throw TimeoutException('getBibleTypesList 시간 초과');
              },
            );
      } catch (e) {
        // orderBy 없이도 실패하면 에러 로깅 후 빈 배열 반환
        print('getBibleTypesList 에러: $e');
        return [];
      }

      final result = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return data;
      }).toList();

      // 클라이언트 측에서 정렬 (TYPE_ID 기준)
      result.sort((a, b) {
        final aId = int.tryParse(a['TYPE_ID']?.toString() ?? '999') ?? 999;
        final bId = int.tryParse(b['TYPE_ID']?.toString() ?? '999') ?? 999;
        return aId.compareTo(bId);
      });

      return result;
    } catch (e) {
      return [];
    }
  }

  // 성경 읽기 시작일 저장
  Future<void> saveBibleStart({
    required String userId, // 사용자 UID
    required String startYmd, // YYYY-MM-DD 형식
    required String typeId,
  }) async {
    try {
      // 1. bible_start 컬렉션에 저장
      await _firestore.collection('bible_start').doc(userId).set({
        'user_id': userId,
        'start_ymd': startYmd,
        'type_id': typeId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // 2. bible_history 컬렉션에 저장 (MySQL 쿼리 기반)
      // INSERT INTO bible_history(user_id, type_id, complete_reading)
      // SELECT bs.user_id, bs.type_id, 0
      // FROM bible_start bs
      // WHERE 1 = 1
      //   AND bs.user_id = 로그인 ID
      //   and bs.user_id NOT IN (SELECT bh.user_id
      //                           FROM bible_history bh
      //                           WHERE bh.user_id = bs.user_id
      //                             AND bh.type_id = bs.type_id)

      // bible_history에 같은 user_id와 type_id 조합이 있는지 확인
      final existingHistory = await _firestore
          .collection('bible_history')
          .where('user_id', isEqualTo: userId)
          .where('type_id', isEqualTo: typeId)
          .limit(1)
          .get();

      // 같은 user_id와 type_id 조합이 없으면 저장
      if (existingHistory.docs.isEmpty) {
        await _firestore.collection('bible_history').add({
          'user_id': userId,
          'type_id': typeId,
          'complete_reading': 0,
        });
      }
    } catch (e) {
      rethrow;
    }
  }

  // 성경 읽기 시작일 가져오기
  Future<Map<String, dynamic>?> getBibleStart({required String userId}) async {
    try {
      final doc = await _firestore
          .collection('bible_start')
          .doc(userId)
          .get()
          .timeout(
            const Duration(seconds: 3), // 타임아웃 추가 (3초)
            onTimeout: () {
              throw TimeoutException('getBibleStart 시간 초과');
            },
          );

      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      // 타임아웃이나 에러 발생 시 null 반환
      return null;
    }
  }

  // 현재 사용자의 bible_start 존재 여부 확인 (users 컬렉션의 uid와 bible_start의 user_id 비교)
  Future<bool> checkBibleStartExists({required String userId}) async {
    try {
      // 문서 ID로 직접 확인 (가장 빠른 방법)
      final doc = await _firestore
          .collection('bible_start')
          .doc(userId)
          .get()
          .timeout(
            const Duration(seconds: 2), // 3초에서 2초로 단축
            onTimeout: () {
              // 타임아웃 시 빈 문서 반환
              throw TimeoutException('bible_start 확인 시간 초과');
            },
          );

      // 캐시 업데이트
      final exists = doc.exists;
      _bibleStartCache = exists ? 'Y' : 'N';

      // 문서가 존재하면 true 반환 (문서 ID가 userId와 일치하면 해당 사용자의 데이터)
      if (doc.exists) {
        final data = doc.data();
        // 데이터가 있고 user_id 필드가 있으면 확인, 없으면 문서 존재만으로 판단
        if (data != null) {
          final bibleStartUserId = data['user_id'] as String?;
          // user_id 필드가 있으면 일치 여부 확인, 없으면 문서 존재만으로 판단
          if (bibleStartUserId == null || bibleStartUserId == userId) {
            return true;
          }
          // user_id가 다르면 false
          return false;
        }
        // 문서가 존재하면 true (데이터가 없어도 문서가 존재하면 true)
        return true;
      }

      // 문서 ID로 찾지 못한 경우에만 user_id 필드로 검색 (드물게 발생)
      final querySnapshot = await _firestore
          .collection('bible_start')
          .where('user_id', isEqualTo: userId)
          .limit(1)
          .get()
          .timeout(
            const Duration(seconds: 2), // 3초에서 2초로 단축
            onTimeout: () {
              // 타임아웃 시 빈 쿼리 결과 반환
              throw TimeoutException('bible_start 쿼리 시간 초과');
            },
          );

      return querySnapshot.docs.isNotEmpty;
    } catch (e) {
      // 에러 발생 시 false 반환 (기본값)
      return false;
    }
  }

  // 성경 읽기 시작일 초기화 (값이 없으면 현재일로 등록)
  Future<void> initializeBibleStart({required String userId}) async {
    try {
      final existing = await getBibleStart(userId: userId);

      if (existing == null) {
        // 값이 없으면 현재일로 등록
        final now = DateTime.now();
        final startYmd =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

        // type_id가 가장 작은 값 가져오기
        final bibleTypes = await getBibleTypesList();
        String defaultTypeId = '10';
        if (bibleTypes.isNotEmpty) {
          bibleTypes.sort((a, b) {
            final aId = int.tryParse(a['TYPE_ID']?.toString() ?? '999') ?? 999;
            final bId = int.tryParse(b['TYPE_ID']?.toString() ?? '999') ?? 999;
            return aId.compareTo(bId);
          });
          defaultTypeId = bibleTypes.first['TYPE_ID']?.toString() ?? '10';
        }

        await saveBibleStart(
          userId: userId,
          startYmd: startYmd,
          typeId: defaultTypeId,
        );
      }
    } catch (e) {
      rethrow;
    }
  }

  // 엑셀 파일을 읽어서 bible_url 컬렉션에 저장
  Future<void> importBibleUrlFromExcel() async {
    try {
      // 이미 데이터가 있는지 확인 (중복 저장 방지)
      final existingDocs = await _firestore
          .collection('bible_url')
          .limit(1)
          .get();
      if (existingDocs.docs.isNotEmpty) {
        return;
      }

      // assets에서 엑셀 파일 읽기
      // Flutter 웹에서는 경로가 다르게 처리될 수 있으므로 여러 경로 시도
      List<String> possiblePaths = [
        'assets/bible_reading.xlsx',
        'bible_reading.xlsx',
      ];

      ByteData? data;

      for (String assetPath in possiblePaths) {
        try {
          data = await rootBundle.load(assetPath);
          break;
        } catch (e) {
          continue;
        }
      }

      if (data == null) {
        throw Exception('모든 경로에서 엑셀 파일을 찾을 수 없습니다. 파일이 assets 폴더에 있는지 확인하세요.');
      }

      final Uint8List bytes = data.buffer.asUint8List();

      // 엑셀 파일 파싱
      final excel = Excel.decodeBytes(bytes);

      // 첫 번째 시트 가져오기
      final sheet = excel.tables[excel.tables.keys.first];
      if (sheet == null) {
        throw Exception('엑셀 파일에 시트가 없습니다.');
      }

      // 첫 번째 행이 필드명
      List<String> fieldNames = [];
      if (sheet.rows.isNotEmpty) {
        for (var cell in sheet.rows[0]) {
          if (cell != null) {
            fieldNames.add(cell.value.toString());
          }
        }
      }

      // 두 번째 행부터 데이터 읽기
      int rowIndex = 0;

      for (var row in sheet.rows) {
        if (rowIndex == 0) {
          // 첫 번째 행은 필드명이므로 건너뛰기
          rowIndex++;
          continue;
        }

        try {
          // 행 데이터를 Map으로 변환
          Map<String, String> rowData = {};
          bool hasData = false;

          for (
            int colIndex = 0;
            colIndex < fieldNames.length && colIndex < row.length;
            colIndex++
          ) {
            final cell = row[colIndex];
            final fieldName = fieldNames[colIndex];

            if (cell != null) {
              final value = cell.value?.toString() ?? '';
              rowData[fieldName] = value;
              if (value.isNotEmpty) {
                hasData = true;
              }
            } else {
              rowData[fieldName] = '';
            }
          }

          // 데이터가 있는 행만 저장
          if (hasData) {
            // Firestore에 저장 (문서 ID는 자동 생성)
            await _firestore.collection('bible_url').add(rowData);
          }
        } catch (e) {}

        rowIndex++;
      }
    } catch (e) {
      rethrow;
    }
  }

  // bible_reading 컬렉션에 데이터 저장 (MySQL 쿼리 기반)
  // insert into bible_reading (user_id, bible_ymd, bible_id, complete_yn)
  // SELECT   bs.user_id,
  //          DATE_ADD(bs.start_ymd , (cast(br.seq as unsigned) – 1)),
  //          bu.bible_id,
  //          'N'
  // from bible_start bs, bible_url bu
  // WHERE 1 = 1
  //   AND bs.type_id = bu.type_id
  //   and bs.user_id = 로그인 ID
  Future<void> saveBibleReading({required String userId}) async {
    try {
      // 1. bible_start에서 사용자 정보 가져오기
      final bibleStartDoc = await _firestore
          .collection('bible_start')
          .doc(userId)
          .get()
          .timeout(
            const Duration(seconds: 5), // 타임아웃 추가 (5초 - 저장 작업이므로 조금 더 여유)
            onTimeout: () {
              throw TimeoutException('bible_start 조회 시간 초과');
            },
          );

      if (!bibleStartDoc.exists) {
        throw Exception('bible_start 데이터가 없습니다.');
      }

      final bibleStartData = bibleStartDoc.data();
      if (bibleStartData == null) {
        throw Exception('bible_start 데이터가 비어있습니다.');
      }

      final startYmd = bibleStartData['start_ymd'] as String?;
      final typeId = bibleStartData['type_id'] as String?;

      if (startYmd == null || typeId == null) {
        throw Exception('bible_start에 start_ymd 또는 type_id가 없습니다.');
      }

      // start_ymd를 DateTime으로 변환
      final startDate = DateTime.parse(startYmd);

      // 2. bible_reading 컬렉션에 데이터가 있는지 확인 (user_id로 필터링)
      final existingReadingQuery = _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId);

      final firstCheck = await existingReadingQuery.limit(1).get();
      final hasExistingData = firstCheck.docs.isNotEmpty;

      // 3. bible_reading 컬렉션에 데이터가 있으면 전체 삭제
      if (hasExistingData) {
        QuerySnapshot? existingReadingSnapshot;

        do {
          existingReadingSnapshot = await existingReadingQuery.limit(500).get();

          if (existingReadingSnapshot.docs.isNotEmpty) {
            final batch = _firestore.batch();
            for (var doc in existingReadingSnapshot.docs) {
              batch.delete(doc.reference);
            }
            await batch.commit();
          }
        } while (existingReadingSnapshot.docs.length == 500);
      }

      // 4. bible_url에서 type_id가 일치하는 모든 문서 가져오기
      final bibleUrlDocs = await _firestore
          .collection('bible_url')
          .where('type_id', isEqualTo: typeId)
          .get();

      if (bibleUrlDocs.docs.isEmpty) {
        // bible_url에 데이터가 없으면 pass
        return;
      }

      // 5. 각 bible_url 문서에 대해 bible_reading에 저장
      // Firestore 배치 제한(500개)을 고려하여 여러 배치로 나누어 저장
      const int batchLimit = 500;
      WriteBatch? currentBatch;
      int batchOperationCount = 0;

      for (var bibleUrlDoc in bibleUrlDocs.docs) {
        final bibleUrlData = bibleUrlDoc.data();

        // 필드명 확인 (엑셀에서 가져온 필드명 사용)
        // 대소문자 구분 없이 찾기
        String? bibleId;
        String? seqStr;

        // bible_id 필드 찾기 (다양한 필드명 시도)
        for (var key in bibleUrlData.keys) {
          final lowerKey = key.toLowerCase();
          if (lowerKey == 'bible_id' ||
              lowerKey == 'bibleid' ||
              lowerKey == 'bible-id') {
            bibleId = bibleUrlData[key]?.toString() ?? '';
            break;
          }
        }

        // seq 필드 찾기 (다양한 필드명 시도)
        for (var key in bibleUrlData.keys) {
          final lowerKey = key.toLowerCase();
          if (lowerKey == 'seq' ||
              lowerKey == '순서' ||
              lowerKey == 'sequence' ||
              lowerKey == 'seq_no' ||
              lowerKey == 'seqno') {
            seqStr = bibleUrlData[key]?.toString() ?? '';
            break;
          }
        }

        if (bibleId == null ||
            bibleId.isEmpty ||
            seqStr == null ||
            seqStr.isEmpty) {
          continue; // 필수 필드가 없으면 건너뛰기
        }

        // seq를 정수로 변환
        final seq = int.tryParse(seqStr) ?? 0;
        if (seq <= 0) {
          continue; // seq가 유효하지 않으면 건너뛰기
        }

        // bible_ymd 계산: start_ymd + (seq - 1) 일
        final bibleYmd = startDate.add(Duration(days: seq - 1));

        // 2월 29일이면 건너뛰기
        if (bibleYmd.month == 2 && bibleYmd.day == 29) {
          continue;
        }

        final bibleYmdStr = DateFormat('yyyy-MM-dd').format(bibleYmd);

        // bible_reading에 저장할 데이터
        final readingData = {
          'user_id': userId,
          'bible_ymd': bibleYmdStr,
          'bible_id': bibleId,
          'complete_yn': 'N',
        };

        // 배치가 없거나 가득 찬 경우 새 배치 생성
        if (currentBatch == null || batchOperationCount >= batchLimit) {
          if (currentBatch != null) {
            await currentBatch.commit();
          }
          currentBatch = _firestore.batch();
          batchOperationCount = 0;
        }

        // 문서 ID는 자동 생성
        final readingRef = _firestore.collection('bible_reading').doc();
        currentBatch.set(readingRef, readingData);
        batchOperationCount++;
      }

      // 마지막 배치 커밋
      if (currentBatch != null && batchOperationCount > 0) {
        await currentBatch.commit();
      }
    } catch (e) {
      rethrow;
    }
  }

  // bible_history에서 사용자의 완독 횟수 가져오기
  // SELECT bh.type_id as p_type_id, bh.complete_reading p_cnt
  // FROM bible_history bh
  // WHERE bh.user_id = 로그인 ID
  Future<Map<String, int>> getBibleHistory({required String userId}) async {
    try {
      final historyDocs = await _firestore
          .collection('bible_history')
          .where('user_id', isEqualTo: userId)
          .get()
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () {
              throw TimeoutException('getBibleHistory 시간 초과');
            },
          );

      // type_id를 키로, complete_reading을 값으로 하는 Map 생성
      final Map<String, int> historyMap = {};

      for (var doc in historyDocs.docs) {
        final data = doc.data();
        final typeId = data['type_id']?.toString() ?? '';
        final completeReading = data['complete_reading'];

        if (typeId.isNotEmpty) {
          // complete_reading을 정수로 변환
          int count = 0;
          if (completeReading != null) {
            if (completeReading is int) {
              count = completeReading;
            } else if (completeReading is String) {
              count = int.tryParse(completeReading) ?? 0;
            }
          }
          historyMap[typeId] = count;
        }
      }

      return historyMap;
    } catch (e) {
      return {};
    }
  }

  // bible_url과 bible_reading을 조인하여 선택된 날짜의 성경 읽기 데이터 가져오기
  // SELECT bu.bible_id as p_bible_id, bu.seq as p_seq,
  //        bu.title as p_title, bu.url as p_url
  // FROM bible_url bu, bible_reading br
  // WHERE 1 = 1
  //   AND bu.bible_id = br.bible_id
  //   AND br.bible_ymd = 선택된 날짜
  //   AND br.user_id = 로그인 사용자
  Future<Map<String, dynamic>?> getBibleReadingByDate({
    required String userId,
    required String bibleYmd, // YYYY-MM-DD 형식
  }) async {
    try {
      // bible_reading에서 해당 날짜와 사용자의 데이터 조회
      final readingDocs = await _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId)
          .where('bible_ymd', isEqualTo: bibleYmd)
          .limit(1)
          .get();

      if (readingDocs.docs.isEmpty) {
        return null;
      }

      final readingData = readingDocs.docs.first.data();
      final bibleId = readingData['bible_id']?.toString() ?? '';

      if (bibleId.isEmpty) {
        return null;
      }

      // bible_url에서 해당 bible_id를 문서 ID로 직접 조회 (where 쿼리보다 훨씬 빠름)
      try {
        final urlDoc = await _firestore
            .collection('bible_url')
            .doc(bibleId)
            .get();

        if (!urlDoc.exists) {
          // 문서 ID로 찾지 못한 경우, 기존 방식으로 fallback (필드명이 다른 경우 대비)
          final urlDocs = await _firestore
              .collection('bible_url')
              .where('bible_id', isEqualTo: bibleId)
              .limit(1)
              .get();

          if (urlDocs.docs.isEmpty) {
            // bible_id 필드명이 다른 경우 시도
            final urlDocs2 = await _firestore
                .collection('bible_url')
                .where('BIBLE_ID', isEqualTo: bibleId)
                .limit(1)
                .get();

            if (urlDocs2.docs.isEmpty) {
              return null;
            }

            final urlData = urlDocs2.docs.first.data();
            final seq = urlData['SEQ'] ?? urlData['seq'] ?? '';
            final title = urlData['TITLE'] ?? urlData['title'] ?? '';
            final url = urlData['URL'] ?? urlData['url'] ?? '';
            final typeId = urlData['TYPE_ID'] ?? urlData['type_id'] ?? '';

            final completeYn = readingData['complete_yn']?.toString() ?? 'N';

            return {
              'bible_id': bibleId,
              'seq': seq.toString(),
              'title': title.toString(),
              'url': url.toString(),
              'complete_yn': completeYn,
              'type_id': typeId.toString(),
            };
          }

          final urlData = urlDocs.docs.first.data();
          final seq = urlData['seq'] ?? urlData['SEQ'] ?? '';
          final title = urlData['title'] ?? urlData['TITLE'] ?? '';
          final url = urlData['url'] ?? urlData['URL'] ?? '';
          final typeId = urlData['type_id'] ?? urlData['TYPE_ID'] ?? '';
          final completeYn = readingData['complete_yn']?.toString() ?? 'N';

          return {
            'bible_id': bibleId,
            'seq': seq.toString(),
            'title': title.toString(),
            'url': url.toString(),
            'complete_yn': completeYn,
            'type_id': typeId.toString(),
          };
        }

        // 문서 ID로 직접 조회 성공
        final urlData = urlDoc.data();
        if (urlData == null) {
          return null;
        }

        final seq = urlData['seq'] ?? urlData['SEQ'] ?? '';
        final title = urlData['title'] ?? urlData['TITLE'] ?? '';
        final url = urlData['url'] ?? urlData['URL'] ?? '';
        final typeId = urlData['type_id'] ?? urlData['TYPE_ID'] ?? '';
        final completeYn = readingData['complete_yn']?.toString() ?? 'N';

        return {
          'bible_id': bibleId,
          'seq': seq.toString(),
          'title': title.toString(),
          'url': url.toString(),
          'complete_yn': completeYn,
          'type_id': typeId.toString(),
        };
      } catch (e) {
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  // bible_reading 컬렉션의 complete_yn 필드 업데이트
  // UPDATE bible_reading br
  // SET br.complete_yn = 'Y' or 'N'
  // WHERE br.user_id = userId
  //   AND br.bible_ymd = bibleYmd
  Future<void> updateBibleReadingComplete({
    required String userId,
    required String bibleYmd, // YYYY-MM-DD 형식
    required bool isComplete, // true면 'Y', false면 'N'
  }) async {
    try {
      final completeYn = isComplete ? 'Y' : 'N';

      // bible_reading 컬렉션에서 해당 조건의 문서 조회
      final readingDocs = await _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId)
          .where('bible_ymd', isEqualTo: bibleYmd)
          .get();

      if (readingDocs.docs.isEmpty) {
        throw Exception(
          'bible_reading 문서를 찾을 수 없습니다. user_id: $userId, bible_ymd: $bibleYmd',
        );
      }

      // 모든 매칭되는 문서 업데이트 (일반적으로는 1개만 있지만)
      final batch = _firestore.batch();
      for (var doc in readingDocs.docs) {
        batch.update(doc.reference, {'complete_yn': completeYn});
      }

      try {
        await batch.commit().timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            throw TimeoutException(
              'batch.commit() 타임아웃',
              const Duration(seconds: 10),
            );
          },
        );
      } catch (e) {
        rethrow;
      }
    } catch (e) {
      rethrow;
    }
  }

  // bible_reading 컬렉션에서 complete_yn = 'Y'인 날짜 목록 가져오기
  // SELECT br.bible_ymd
  // FROM bible_reading br
  // WHERE br.user_id = userId
  //   AND br.complete_yn = 'Y'
  //   AND br.bible_ymd >= startDate
  //   AND br.bible_ymd <= endDate
  Future<Set<String>> getCompletedDates({
    required String userId,
    required String startDate, // YYYY-MM-DD 형식
    required String endDate, // YYYY-MM-DD 형식
  }) async {
    try {
      // 완료된 날짜 조회 시작

      // 인덱스를 사용하여 서버 측에서 필터링 시도 (더 빠름)
      // user_id, complete_yn, bible_ymd 복합 인덱스 필요
      try {
        final readingDocs = await _firestore
            .collection('bible_reading')
            .where('user_id', isEqualTo: userId)
            .where('complete_yn', isEqualTo: 'Y')
            .where('bible_ymd', isGreaterThanOrEqualTo: startDate)
            .where('bible_ymd', isLessThanOrEqualTo: endDate)
            .get()
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () {
                throw TimeoutException('getCompletedDates 시간 초과');
              },
            );

        final completedDates = <String>{};
        for (var doc in readingDocs.docs) {
          final data = doc.data();
          final bibleYmd = data['bible_ymd']?.toString() ?? '';

          if (bibleYmd.isNotEmpty) {
            completedDates.add(bibleYmd);
          }
        }
        return completedDates;
      } catch (e) {
        // 인덱스가 아직 생성 중이거나 오류가 발생한 경우 fallback
        if (e.toString().contains('index') ||
            e.toString().contains('failed-precondition')) {
          // 인덱스가 아직 생성 중입니다. 클라이언트 측 필터링으로 fallback
          final readingDocs = await _firestore
              .collection('bible_reading')
              .where('user_id', isEqualTo: userId)
              .where('complete_yn', isEqualTo: 'Y')
              .get()
              .timeout(
                const Duration(seconds: 2),
                onTimeout: () {
                  throw TimeoutException('getCompletedDates fallback 시간 초과');
                },
              );

          final completedDates = <String>{};
          for (var doc in readingDocs.docs) {
            final data = doc.data();
            final bibleYmd = data['bible_ymd']?.toString() ?? '';

            // 클라이언트 측에서 날짜 범위 필터링 (YYYY-MM-DD 형식이므로 문자열 비교 가능)
            if (bibleYmd.isNotEmpty &&
                bibleYmd.compareTo(startDate) >= 0 &&
                bibleYmd.compareTo(endDate) <= 0) {
              completedDates.add(bibleYmd);
            }
          }
          return completedDates;
        } else {
          // 다른 오류인 경우 재throw
          rethrow;
        }
      }
    } catch (e) {
      // 완료된 날짜 조회 오류
      return {};
    }
  }

  // bible_reading 컬렉션에서 특정 날짜들을 제외한 모든 날짜의 complete_yn을 'Y'로 업데이트
  // UPDATE bible_reading br
  // SET br.complete_yn = 'Y'
  // WHERE br.bible_ymd NOT IN ('2025-12-30', '2025-12-31')
  //   AND br.user_id = 로그인 유저
  Future<void> updateBibleReadingCompleteExceptDates({
    required String userId,
    required List<String> excludeDates, // 제외할 날짜 목록 (YYYY-MM-DD 형식)
  }) async {
    try {
      // 사용자의 모든 bible_reading 문서 조회
      final readingDocs = await _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId)
          .get();

      if (readingDocs.docs.isEmpty) {
        return;
      }

      // 배치 업데이트 (Firestore 배치 제한: 500개)
      const int batchLimit = 500;
      WriteBatch? currentBatch;
      int batchOperationCount = 0;
      int updateCount = 0;
      final List<String> updatedDates = [];

      for (var doc in readingDocs.docs) {
        final data = doc.data();
        final bibleYmd = data['bible_ymd']?.toString() ?? '';

        // 제외할 날짜 목록에 포함되지 않은 경우만 업데이트
        if (bibleYmd.isNotEmpty && !excludeDates.contains(bibleYmd)) {
          // 배치가 없거나 가득 찬 경우 새 배치 생성
          if (currentBatch == null || batchOperationCount >= batchLimit) {
            if (currentBatch != null) {
              await currentBatch.commit();
            }
            currentBatch = _firestore.batch();
            batchOperationCount = 0;
          }

          currentBatch.update(doc.reference, {'complete_yn': 'Y'});
          batchOperationCount++;
          updateCount++;
          updatedDates.add(bibleYmd);
        }
      }

      // 마지막 배치 커밋
      if (currentBatch != null && batchOperationCount > 0) {
        await currentBatch.commit();
      }

      if (updateCount > 0) {}
    } catch (e) {
      rethrow;
    }
  }

  // bible_reading 컬렉션에서 complete_yn = 'Y'인 문서 개수 조회
  // SELECT count(br.user_id) p_cnt
  // FROM bible_reading br
  // WHERE br.user_id = userId
  //   AND br.complete_yn = 'Y'
  Future<int> getCompleteReadingCount({required String userId}) async {
    try {
      final readingDocs = await _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId)
          .where('complete_yn', isEqualTo: 'Y')
          .get();

      return readingDocs.docs.length;
    } catch (e) {
      return 0;
    }
  }

  // bible_history 컬렉션의 complete_reading을 +1 증가
  // UPDATE bible_history bh
  // SET bh.complete_reading = bh.complete_reading + 1
  // WHERE bh.user_id = userId
  //   AND bh.type_id = typeId
  Future<void> incrementBibleHistoryCompleteReading({
    required String userId,
    required String typeId,
  }) async {
    try {
      // bible_history에서 해당 user_id와 type_id 조합 찾기
      final historyDocs = await _firestore
          .collection('bible_history')
          .where('user_id', isEqualTo: userId)
          .where('type_id', isEqualTo: typeId)
          .limit(1)
          .get();

      if (historyDocs.docs.isEmpty) {
        return;
      }

      final doc = historyDocs.docs.first;
      final currentData = doc.data();
      final currentCompleteReading = currentData['complete_reading'];

      // 현재 complete_reading 값을 정수로 변환
      int currentCount = 0;
      if (currentCompleteReading != null) {
        if (currentCompleteReading is int) {
          currentCount = currentCompleteReading;
        } else if (currentCompleteReading is String) {
          currentCount = int.tryParse(currentCompleteReading) ?? 0;
        }
      }

      // +1 증가
      await doc.reference.update({'complete_reading': currentCount + 1});

      // 1독을 한후에 전역변수 'N'으로 설정하여  설정화면에서 성경시작일을 등록(수정)할 수 있도록 함
      FirestoreService.setBibleStartCache('N');
    } catch (e) {
      rethrow;
    }
  }

  // 사용자의 모든 bible_reading 문서 삭제
  // DELETE FROM bible_reading WHERE user_id = userId
  Future<void> deleteAllBibleReading({required String userId}) async {
    try {
      // 사용자의 모든 bible_reading 문서 조회
      final readingDocs = await _firestore
          .collection('bible_reading')
          .where('user_id', isEqualTo: userId)
          .get();

      if (readingDocs.docs.isEmpty) {
        return;
      }

      // 배치 삭제 (Firestore 배치 제한: 500개)
      const int batchLimit = 500;
      WriteBatch? currentBatch;
      int batchOperationCount = 0;

      for (var doc in readingDocs.docs) {
        // 배치가 없거나 가득 찬 경우 새 배치 생성
        if (currentBatch == null || batchOperationCount >= batchLimit) {
          if (currentBatch != null) {
            await currentBatch.commit();
          }
          currentBatch = _firestore.batch();
          batchOperationCount = 0;
        }

        currentBatch.delete(doc.reference);
        batchOperationCount++;
      }

      // 마지막 배치 커밋
      if (currentBatch != null && batchOperationCount > 0) {
        await currentBatch.commit();
      }
    } catch (e) {
      rethrow;
    }
  }

  // 알림 시간 저장 (FCM 토큰 포함)
  Future<void> saveNotificationTime({
    required String userId,
    required int hour,
    required int minute,
    String? fcmToken,
  }) async {
    try {
      // 기존 데이터 확인 (읽기 1회)
      final doc = await _firestore
          .collection('user_notifications')
          .doc(userId)
          .get();

      // 기존 데이터와 비교하여 실제로 변경된 경우에만 업데이트
      if (doc.exists) {
        final existingData = doc.data();
        final existingHour = existingData?['hour'] as int?;
        final existingMinute = existingData?['minute'] as int?;
        final existingToken = existingData?['fcm_token']?.toString();
        final existingEnabled = existingData?['enabled'] as bool?;

        // 모든 값이 동일하면 업데이트하지 않음
        if (existingHour == hour &&
            existingMinute == minute &&
            existingToken == fcmToken &&
            existingEnabled == true) {
          return;
        }
      }

      final data = {
        'user_id': userId,
        'hour': hour,
        'minute': minute,
        'enabled': true, // 알림 활성화
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // FCM 토큰이 있으면 추가
      if (fcmToken != null && fcmToken.isNotEmpty) {
        data['fcm_token'] = fcmToken;
      }

      await _firestore
          .collection('user_notifications')
          .doc(userId)
          .set(data, SetOptions(merge: true));
    } catch (e) {
      rethrow;
    }
  }

  // FCM 토큰 저장
  Future<void> saveFCMToken({
    required String userId,
    required String fcmToken,
  }) async {
    try {
      await _firestore.collection('user_notifications').doc(userId).set({
        'user_id': userId,
        'fcm_token': fcmToken,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      rethrow;
    }
  }

  // 알림 시간 삭제
  Future<void> deleteNotificationTime({required String userId}) async {
    try {
      await _firestore.collection('user_notifications').doc(userId).delete();
    } catch (e) {
      rethrow;
    }
  }

  // 알림 시간 가져오기
  Future<Map<String, dynamic>?> getNotificationTime({
    required String userId,
  }) async {
    try {
      final doc = await _firestore
          .collection('user_notifications')
          .doc(userId)
          .get();

      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<void> saveBibleUser({
    required String userId,
    required String teamId,
    required String role,
  }) async {
    try {
      await _firestore.collection('bible_user').add({
        'user_id': userId,
        'team_id': teamId,
        'role': role,
        'join_date': FieldValue.serverTimestamp(),
        'status': 'active',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getBibleUserByUserId({
    required String userId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('user_id', isEqualTo: userId)
          .where('status', isEqualTo: 'active')
          .get();

      return querySnapshot.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getBibleUserByTeamId({
    required String teamId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('team_id', isEqualTo: teamId)
          .where('status', isEqualTo: 'active')
          .get();

      return querySnapshot.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> updateBibleUserStatus({
    required String bibleUserId,
    required String status,
  }) async {
    try {
      await _firestore.collection('bible_user').doc(bibleUserId).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateBibleUserManager({
    required String bibleUserId,
    required String managerYn,
  }) async {
    try {
      await _firestore.collection('bible_user').doc(bibleUserId).update({
        'manager_yn': managerYn,
        'role': managerYn == 'Y' ? 'leader' : 'member',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<bool> checkRoomNameExists({required String roomName}) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_room')
          .where('room_name', isEqualTo: roomName)
          .limit(1)
          .get();

      return querySnapshot.docs.isNotEmpty;
    } catch (e) {
      rethrow;
    }
  }

  Future<String> saveBibleRoom({
    required String roomName,
    required String userId,
    required String typeId,
  }) async {
    try {
      final docRef = await _firestore.collection('bible_room').add({
        'room_name': roomName,
        'user_id': userId,
        'type_id': typeId,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return docRef.id;
    } catch (e) {
      rethrow;
    }
  }

  Future<String?> getBibleRoomIdByRoomName({required String roomName}) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_room')
          .where('room_name', isEqualTo: roomName)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        return querySnapshot.docs.first.id;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> getBibleRoomById({
    required String roomId,
  }) async {
    try {
      final doc = await _firestore.collection('bible_room').doc(roomId).get();

      if (doc.exists) {
        return {'id': doc.id, ...doc.data()!};
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<void> saveBibleUserAsLeader({
    required String roomId,
    required String userId,
    required String typeId,
  }) async {
    try {
      await _firestore.collection('bible_user').add({
        'room_id': roomId,
        'team_id': roomId,
        'user_id': userId,
        'manager_yn': 'Y',
        'type_id': typeId,
        'role': 'leader',
        'status': 'active',
        'join_date': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> saveBibleUserAsMember({
    required String roomId,
    required String userId,
    required String typeId,
  }) async {
    try {
      await _firestore.collection('bible_user').add({
        'room_id': roomId,
        'team_id': roomId,
        'user_id': userId,
        'manager_yn': 'N',
        'type_id': typeId,
        'role': 'member',
        'status': 'active',
        'join_date': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getBibleUserByRoomId({
    required String roomId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('room_id', isEqualTo: roomId)
          .where('status', isEqualTo: 'active')
          .get();

      return querySnapshot.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> getUserById({required String userId}) async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();

      if (doc.exists) {
        return {'id': doc.id, ...doc.data()!};
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> getUsersByIds({
    required List<String> userIds,
  }) async {
    try {
      final Map<String, Map<String, dynamic>> usersMap = {};
      const int batchSize = 10;

      for (int i = 0; i < userIds.length; i += batchSize) {
        final batch = userIds.skip(i).take(batchSize).toList();
        final futures = batch.map((userId) async {
          try {
            final doc = await _firestore.collection('users').doc(userId).get();
            if (doc.exists) {
              return {'id': doc.id, ...doc.data()!};
            }
            return null;
          } catch (e) {
            return null;
          }
        });

        final results = await Future.wait(futures);
        for (int j = 0; j < batch.length; j++) {
          final user = results[j];
          if (user != null) {
            usersMap[batch[j]] = user as Map<String, dynamic>;
          }
        }
      }

      return usersMap;
    } catch (e) {
      return {};
    }
  }

  Future<Map<String, Map<String, dynamic>>> getBibleReadingByDateBatch({
    required List<String> userIds,
    required String bibleYmd,
  }) async {
    try {
      final Map<String, Map<String, dynamic>> readingMap = {};
      const int batchSize = 10;

      for (int i = 0; i < userIds.length; i += batchSize) {
        final batch = userIds.skip(i).take(batchSize).toList();
        final futures = batch.map((userId) async {
          try {
            final readingDocs = await _firestore
                .collection('bible_reading')
                .where('user_id', isEqualTo: userId)
                .where('bible_ymd', isEqualTo: bibleYmd)
                .limit(1)
                .get();

            if (readingDocs.docs.isEmpty) {
              return null;
            }

            final readingData = readingDocs.docs.first.data();
            final bibleId = readingData['bible_id']?.toString() ?? '';

            if (bibleId.isEmpty) {
              return null;
            }

            try {
              final urlDoc = await _firestore
                  .collection('bible_url')
                  .doc(bibleId)
                  .get();

              if (!urlDoc.exists) {
                final urlDocs = await _firestore
                    .collection('bible_url')
                    .where('bible_id', isEqualTo: bibleId)
                    .limit(1)
                    .get();

                if (urlDocs.docs.isEmpty) {
                  final urlDocs2 = await _firestore
                      .collection('bible_url')
                      .where('BIBLE_ID', isEqualTo: bibleId)
                      .limit(1)
                      .get();

                  if (urlDocs2.docs.isEmpty) {
                    return null;
                  }
                  return {
                    ...readingData,
                    'url': urlDocs2.docs.first.data()['url'],
                  };
                }
                return {
                  ...readingData,
                  'url': urlDocs.docs.first.data()['url'],
                };
              }

              return {...readingData, 'url': urlDoc.data()?['url']};
            } catch (e) {
              return readingData;
            }
          } catch (e) {
            return null;
          }
        });

        final results = await Future.wait(futures);
        for (int j = 0; j < batch.length; j++) {
          final reading = results[j];
          if (reading != null) {
            readingMap[batch[j]] = reading as Map<String, dynamic>;
          }
        }
      }

      return readingMap;
    } catch (e) {
      return {};
    }
  }

  Future<Map<String, int>> getCompleteReadingCountBatch({
    required List<String> userIds,
  }) async {
    try {
      final Map<String, int> countMap = {};

      final readingDocs = await _firestore
          .collection('bible_reading')
          .where(
            'user_id',
            whereIn: userIds.length > 10 ? userIds.take(10).toList() : userIds,
          )
          .where('complete_yn', isEqualTo: 'Y')
          .get();

      final Map<String, int> tempCountMap = {};
      for (var doc in readingDocs.docs) {
        final userId = doc.data()['user_id']?.toString() ?? '';
        if (userId.isNotEmpty) {
          tempCountMap[userId] = (tempCountMap[userId] ?? 0) + 1;
        }
      }

      if (userIds.length > 10) {
        for (int i = 10; i < userIds.length; i += 10) {
          final batch = userIds.skip(i).take(10).toList();
          final batchDocs = await _firestore
              .collection('bible_reading')
              .where('user_id', whereIn: batch)
              .where('complete_yn', isEqualTo: 'Y')
              .get();

          for (var doc in batchDocs.docs) {
            final userId = doc.data()['user_id']?.toString() ?? '';
            if (userId.isNotEmpty) {
              tempCountMap[userId] = (tempCountMap[userId] ?? 0) + 1;
            }
          }
        }
      }

      for (var userId in userIds) {
        countMap[userId] = tempCountMap[userId] ?? 0;
      }

      return countMap;
    } catch (e) {
      final Map<String, int> defaultMap = {};
      for (var userId in userIds) {
        defaultMap[userId] = 0;
      }
      return defaultMap;
    }
  }

  Future<void> updateBibleRoomName({
    required String roomId,
    required String roomName,
  }) async {
    try {
      await _firestore.collection('bible_room').doc(roomId).update({
        'room_name': roomName,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateBibleRoomUserId({
    required String oldUserId,
    required String newUserId,
    required String typeId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_room')
          .where('user_id', isEqualTo: oldUserId)
          .where('type_id', isEqualTo: typeId)
          .get();

      final batch = _firestore.batch();
      for (var doc in querySnapshot.docs) {
        batch.update(doc.reference, {
          'user_id': newUserId,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteBibleUser({required String userId}) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('user_id', isEqualTo: userId)
          .get();

      final batch = _firestore.batch();
      for (var doc in querySnapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      rethrow;
    }
  }

  Future<int> countBibleUsersByTypeIdExcludingUser({
    required String roomId,
    required String userId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('room_id', isEqualTo: roomId)
          .get();

      int count = 0;
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        final bibleUserId = data['user_id']?.toString() ?? '';
        if (bibleUserId != userId) {
          count++;
        }
      }
      return count;
    } catch (e) {
      return 0;
    }
  }

  Future<void> deleteBibleUsersByTypeId({
    required String typeId,
    required String roomId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_user')
          .where('type_id', isEqualTo: typeId)
          .where('room_id', isEqualTo: roomId)
          .get();

      if (querySnapshot.docs.isEmpty) {
        return;
      }

      const int batchLimit = 500;
      WriteBatch? currentBatch;
      int batchOperationCount = 0;

      for (var doc in querySnapshot.docs) {
        if (currentBatch == null || batchOperationCount >= batchLimit) {
          if (currentBatch != null) {
            await currentBatch.commit();
          }
          currentBatch = _firestore.batch();
          batchOperationCount = 0;
        }

        currentBatch.delete(doc.reference);
        batchOperationCount++;
      }

      if (currentBatch != null && batchOperationCount > 0) {
        await currentBatch.commit();
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteBibleRoomsByTypeId({
    required String typeId,
    required String userId,
  }) async {
    try {
      final querySnapshot = await _firestore
          .collection('bible_room')
          .where('type_id', isEqualTo: typeId)
          .where('user_id', isEqualTo: userId)
          .get();

      if (querySnapshot.docs.isEmpty) {
        return;
      }

      const int batchLimit = 500;
      WriteBatch? currentBatch;
      int batchOperationCount = 0;

      for (var doc in querySnapshot.docs) {
        if (currentBatch == null || batchOperationCount >= batchLimit) {
          if (currentBatch != null) {
            await currentBatch.commit();
          }
          currentBatch = _firestore.batch();
          batchOperationCount = 0;
        }

        currentBatch.delete(doc.reference);
        batchOperationCount++;
      }

      if (currentBatch != null && batchOperationCount > 0) {
        await currentBatch.commit();
      }
    } catch (e) {
      rethrow;
    }
  }

  // 한줄묵상 저장
  Future<void> saveMeditation({
    required String userId,
    required String bibleYmd,
    required String meditationText,
  }) async {
    try {
      await _firestore
          .collection('bible_meditation')
          .doc('${userId}_$bibleYmd')
          .set({
            'user_id': userId,
            'bible_ymd': bibleYmd,
            'meditation_text': meditationText,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
    } catch (e) {
      rethrow;
    }
  }

  // 한줄묵상 조회
  Future<String?> getMeditation({
    required String userId,
    required String bibleYmd,
  }) async {
    try {
      final doc = await _firestore
          .collection('bible_meditation')
          .doc('${userId}_$bibleYmd')
          .get();

      if (doc.exists) {
        final data = doc.data();
        return data?['meditation_text']?.toString();
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
