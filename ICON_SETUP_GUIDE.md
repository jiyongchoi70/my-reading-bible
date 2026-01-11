# 앱 아이콘 설정 가이드

## SVG를 PNG로 변환하는 방법

### 방법 1: 온라인 변환 도구 사용 (추천)

1. **CloudConvert** (https://cloudconvert.com/svg-to-png)
   - SVG 파일 업로드
   - 크기: 1024x1024px 설정
   - PNG로 변환 및 다운로드

2. **Convertio** (https://convertio.co/kr/svg-png/)
   - SVG 파일 업로드
   - 크기: 1024x1024px 설정
   - PNG로 변환

3. **SVG to PNG** (https://svgtopng.com/)
   - SVG 코드 붙여넣기 또는 파일 업로드
   - 크기: 1024x1024px 설정
   - PNG 다운로드

### 방법 2: 직접 PNG 파일 생성

1. **Canva** 사용
   - 1024x1024px 캔버스 생성
   - SVG 내용을 참고하여 디자인
   - PNG로 내보내기

2. **Figma** 사용
   - SVG 파일 import
   - 1024x1024px로 export

## PNG 파일 준비 후 설정

### 1. PNG 파일 저장
- `assets/app_icon.png` 파일로 저장 (1024x1024px)

### 2. pubspec.yaml 수정
```yaml
flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/app_icon.png"  # SVG 대신 PNG
  min_sdk_android: 21
```

### 3. 아이콘 생성
```bash
flutter pub run flutter_launcher_icons
```

## 빠른 변환 방법

### 온라인 SVG to PNG 변환기 사용:
1. https://svgtopng.com/ 접속
2. SVG 코드를 붙여넣기
3. 크기: 1024x1024px 선택
4. "Convert" 클릭
5. PNG 다운로드
6. `assets/app_icon.png`로 저장

## 다크모드 아이콘 (선택사항)

다크모드용 아이콘도 만들고 싶다면:

```yaml
flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/app_icon.png"
  image_path_android: "assets/app_icon.png"
  image_path_ios: "assets/app_icon.png"
  dark_mode:
    image_path: "assets/app_icon_dark.png"  # 다크모드용 아이콘
    image_path_android: "assets/app_icon_dark.png"
    image_path_ios: "assets/app_icon_dark.png"
```

