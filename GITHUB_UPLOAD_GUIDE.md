# GitHub 업로드 가이드

## 작업 순서

### 1단계: .gitignore 확인 및 민감한 파일 제외

민감한 파일들이 이미 .gitignore에 추가되어 있습니다:
- `android/app/google-services.json` (Firebase 설정)
- `android/key.properties` (서명 키 정보)
- `android/upload-keystore.jks` (서명 키 파일)
- `lib/firebase_options.dart` (Firebase 옵션)

### 2단계: 이미 staged된 파일에서 민감한 파일 제거

```powershell
# 이미 staged된 민감한 파일 제거
git rm --cached android/app/google-services.json
git rm --cached android/key.properties
git rm --cached android/upload-keystore.jks
git rm --cached lib/firebase_options.dart
```

### 3단계: 첫 커밋 생성

```powershell
git commit -m "Initial commit: Bible Reading App

- Flutter 앱 초기 설정
- Firebase 연동
- 성경 읽기 기능 구현
- 설정 화면 및 사용자 프로필
- 로그 필터링 스크립트 추가"
```

### 4단계: GitHub 저장소 생성

1. GitHub 웹사이트 접속 (https://github.com)
2. 우측 상단 "+" 버튼 클릭 → "New repository"
3. 저장소 이름 입력 (예: `bible_reading`)
4. 설명 추가 (선택사항)
5. Public 또는 Private 선택
6. "Initialize this repository with a README" 체크 해제 (이미 로컬에 파일이 있으므로)
7. "Create repository" 클릭

### 5단계: Remote 저장소 연결

```powershell
# GitHub 저장소 URL로 변경 (예시)
git remote add origin https://github.com/jiyongchoi70/my-reading-bible.git

# 또는 SSH 사용 시
git remote add origin git@github.com:사용자명/bible_reading.git
```

### 6단계: 브랜치 이름 확인 및 변경 (필요시)

```powershell
# 현재 브랜치 확인
git branch

# main 브랜치가 아니면 변경
git branch -M main
```

### 7단계: GitHub에 Push

```powershell
# 첫 push
git push -u origin main
```

## 주의사항

### 민감한 정보 확인

다음 파일들이 제외되었는지 확인:
- ✅ `android/app/google-services.json`
- ✅ `android/key.properties`
- ✅ `android/upload-keystore.jks`
- ✅ `lib/firebase_options.dart`

### 이미 Push한 경우

만약 실수로 민감한 파일을 push했다면:

```powershell
# Git 히스토리에서 완전히 제거 (주의: 강력한 명령어)
git filter-branch --force --index-filter "git rm --cached --ignore-unmatch android/app/google-services.json" --prune-empty --tag-name-filter cat -- --all

# 강제 push (팀원과 협의 후)
git push origin --force --all
```

## 추가 작업 (선택사항)

### README.md 업데이트

프로젝트 설명, 설치 방법, 사용법 등을 README.md에 추가하세요.

### .gitignore 추가 확인

다음 파일들도 제외하는 것을 권장:
- `.firebase/` (Firebase 캐시)
- `android/local.properties` (로컬 빌드 설정)

## 완료 후

GitHub 저장소에서 다음을 확인:
- ✅ 모든 파일이 올바르게 업로드되었는지
- ✅ 민감한 파일이 제외되었는지
- ✅ README.md가 제대로 표시되는지
