# FCM 서버 푸시 알림 배포 가이드

## 개요
Firebase Cloud Functions를 사용하여 매일 설정된 시간에 FCM 푸시 알림을 전송하는 시스템입니다.

## 구현된 기능
1. **자동 알림 전송**: 매 시간마다 해당 시간에 알림이 설정된 사용자에게 자동으로 푸시 전송
2. **테스트 함수**: HTTP 트리거를 통한 수동 테스트 가능
3. **에러 처리**: 유효하지 않은 FCM 토큰 자동 정리

## 배포 전 준비사항

### 1. Firebase CLI 설치 확인
```bash
firebase --version
```
설치되어 있지 않으면:
```bash
npm install -g firebase-tools
```

### 2. Firebase 로그인
```bash
firebase login
```

### 3. Firebase 프로젝트 확인
```bash
firebase projects:list
```
프로젝트 ID: `bible-calendar-81a2e`

### 4. Node.js 설치 확인
```bash
node --version
```
Node.js 18 이상 필요

## 배포 단계

### 1. Firestore 인덱스 배포
```bash
firebase deploy --only firestore:indexes
```
이 명령은 `user_notifications` 컬렉션의 복합 인덱스를 생성합니다.
- `enabled`, `hour`, `minute` 필드에 대한 복합 인덱스

### 2. Cloud Functions 의존성 설치
```bash
cd functions
npm install
cd ..
```

### 3. Cloud Functions 배포
```bash
firebase deploy --only functions
```

또는 특정 함수만 배포:
```bash
firebase deploy --only functions:sendDailyBibleNotifications
firebase deploy --only functions:testSendNotifications
```

## 배포 후 확인

### 1. Firebase Console에서 확인
1. [Firebase Console](https://console.firebase.google.com/) 접속
2. 프로젝트 선택: `bible-calendar-81a2e`
3. Functions 메뉴로 이동
4. 다음 함수들이 배포되었는지 확인:
   - `sendDailyBibleNotifications` (Pub/Sub 트리거)
   - `testSendNotifications` (HTTP 트리거)

### 2. Cloud Scheduler 확인
1. [Google Cloud Console](https://console.cloud.google.com/) 접속
2. Cloud Scheduler 메뉴로 이동
3. `sendDailyBibleNotifications` 스케줄러가 자동으로 생성되었는지 확인
   - 스케줄: `* * * * *` (매 분마다 실행)
   - 타임존: `Asia/Seoul`

**참고**: Cloud Scheduler가 자동으로 생성되지 않으면 수동으로 생성해야 합니다.

## 테스트

### 1. HTTP 트리거를 통한 테스트
```bash
# 현재 시간에 알림이 설정된 사용자에게 테스트 알림 전송
curl "https://[region]-bible-calendar-81a2e.cloudfunctions.net/testSendNotifications"

# 특정 시간에 알림이 설정된 사용자에게 테스트 알림 전송
curl "https://[region]-bible-calendar-81a2e.cloudfunctions.net/testSendNotifications?hour=15&minute=13"
```

**참고**: `[region]`은 배포된 리전입니다 (예: `asia-northeast3`).

### 2. 앱에서 알림 설정
1. 앱 실행
2. 설정 화면으로 이동
3. "알림 받기" 스위치 활성화
4. 알림 시간 설정 (예: 15:13)
5. 저장

### 3. Firestore에서 확인
1. Firebase Console → Firestore Database
2. `user_notifications` 컬렉션 확인
3. 다음 필드가 저장되었는지 확인:
   - `user_id`: 사용자 UID
   - `hour`: 알림 시간 (시)
   - `minute`: 알림 시간 (분)
   - `enabled`: true
   - `fcm_token`: FCM 토큰

## 로그 확인

### Cloud Functions 로그
```bash
firebase functions:log
```

또는 특정 함수의 로그만 확인:
```bash
firebase functions:log --only sendDailyBibleNotifications
```

### Google Cloud Console에서 확인
1. [Google Cloud Console](https://console.cloud.google.com/) 접속
2. Cloud Functions 메뉴로 이동
3. 함수 선택 → 로그 탭

## 문제 해결

### 1. 인덱스가 아직 생성 중
**증상**: `failed-precondition` 오류
**해결**: Firestore Console에서 인덱스 생성 상태 확인 및 완료 대기

### 2. FCM 토큰이 유효하지 않음
**증상**: `messaging/invalid-registration-token` 오류
**해결**: 자동으로 처리됩니다. 유효하지 않은 토큰은 `enabled: false`로 설정됩니다.

### 3. Cloud Scheduler가 생성되지 않음
**해결**: 수동으로 생성
1. Google Cloud Console → Cloud Scheduler
2. "작업 만들기" 클릭
3. 설정:
   - 이름: `send-daily-bible-notifications`
   - 지역: `asia-northeast3` (또는 배포된 리전)
   - 빈도: `* * * * *` (매 분마다)
   - 타임존: `Asia/Seoul`
   - 대상: `Cloud Pub/Sub`
   - 토픽: `firebase-schedule-sendDailyBibleNotifications-[region]`

## 비용
- Cloud Functions: 무료 할당량 내에서 무료 (월 2백만 호출)
- Cloud Scheduler: 무료 할당량 내에서 무료 (월 3개 작업)
- FCM: 무료

## 참고사항
- 매 분마다 함수가 실행되므로, 하루에 1,440번 실행됩니다.
- 각 실행마다 현재 시간(시:분)에 알림이 설정된 사용자에게만 푸시가 전송됩니다.
- 예: 오후 1시 24분에 알림을 설정하면, 매일 오후 1시 24분에 알림이 발송됩니다.
- 로컬 알림과 FCM 푸시가 함께 작동합니다 (FCM이 더 안정적).

