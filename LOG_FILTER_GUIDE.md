# FrameEvents 로그 필터링 가이드

## 문제
Android에서 다음 시스템 로그들이 너무 많이 출력되어 테스트가 어려운 상황입니다:
- `E/FrameEvents: updateAcquireFence: Did not find frame.`
- `W/ImageReader_JNI: Unable to acquire a buffer item`

## 해결 방법

### 방법 1: PowerShell 스크립트 사용 (권장) ⭐

프로젝트 루트에 `run_filtered.ps1` 파일이 있습니다. 이 스크립트를 실행하면 `FrameEvents`와 `ImageReader_JNI` 로그가 자동으로 필터링됩니다:

```powershell
.\run_filtered.ps1
```

또는 직접 실행:

```powershell
flutter run 2>&1 | ForEach-Object {
    $line = $_
    if ($line -notmatch "FrameEvents" -and 
        $line -notmatch "ImageReader_JNI" -and 
        $line -notmatch "updateAcquireFence" -and
        $line -notmatch "Unable to acquire a buffer item") {
        Write-Host $line
    }
}
```

**주의**: 이 방법은 Flutter의 실시간 출력을 유지하면서 필터링합니다.

### 방법 1-2: 자동 필터링 (debugPrint만)

**이미 설정되어 있습니다!** `main.dart`에 필터링이 설정되어 있어, `debugPrint`를 사용하는 로그는 자동으로 필터링됩니다.

**주의**: `print` 대신 `debugPrint`를 사용해야 필터링이 적용됩니다. 하지만 Android 시스템 로그는 이 방법으로 필터링되지 않습니다.

### 방법 2: adb logcat 필터 사용 (선택사항)

터미널에서 다음 명령어를 사용하여 FrameEvents 로그를 제외하고 출력:

```bash
# FrameEvents 및 ImageReader_JNI 제외
adb logcat | grep -v "FrameEvents" | grep -v "ImageReader_JNI"

# 또는 특정 태그만 보기
adb logcat Flutter:D *:S

# 또는 여러 태그 필터링
adb logcat -s Flutter:D AndroidRuntime:E *:S
```

**adb가 PATH에 없는 경우**: Android SDK의 platform-tools 경로를 PATH에 추가해야 합니다.

일반적인 경로:
- Windows: `C:\Users\사용자명\AppData\Local\Android\Sdk\platform-tools`
- 또는 Flutter SDK 경로: `C:\src\flutter\bin\cache\artifacts\engine\android-x64\platform-tools`

PowerShell에서 임시로 추가:
```powershell
$env:PATH += ";C:\Users\사용자명\AppData\Local\Android\Sdk\platform-tools"
```

### 방법 3: Android Studio Logcat 필터 설정

1. Android Studio의 Logcat 탭 열기
2. 필터 아이콘 클릭
3. "Log Tag" 필드에 다음 입력: `^(?!.*FrameEvents).*$`
4. 또는 "Log Level"을 조정하여 Error 레벨만 보기

### 방법 4: PowerShell에서 필터링 (Windows, adb 불필요)

**주의**: `Select-String`을 사용하면 Flutter의 실시간 출력 형식이 변경되고, hot reload 등 상호작용이 제대로 작동하지 않을 수 있습니다.

**주의**: 이 방법은 Flutter의 실시간 출력 형식이 변경될 수 있습니다. **방법 1(자동 필터링)을 권장합니다.**

만약 추가 필터링이 필요하다면:

```powershell
# 방법 1: adb logcat 필터 사용 (가장 안정적)
adb logcat | Select-String -NotMatch "FrameEvents|ImageReader_JNI"

# 방법 2: Flutter 실행 시 필터링 (주의: 출력 형식 변경됨)
flutter run 2>&1 | Select-String -NotMatch "FrameEvents|ImageReader_JNI"

# 방법 3: Where-Object 사용
flutter run 2>&1 | Where-Object { $_ -notmatch "FrameEvents|ImageReader_JNI" }
```

**중요**: `print` 문은 `debugPrint`로 변경하는 것이 좋습니다. `debugPrint`는 이미 `main.dart`에서 FrameEvents와 ImageReader_JNI를 필터링하도록 설정되어 있습니다.

### 방법 5: CMD (Command Prompt)에서 필터링

```cmd
flutter run 2>&1 | findstr /V "FrameEvents"
```

### 방법 6: Git Bash / WSL에서 필터링

```bash
flutter run 2>&1 | grep -v "FrameEvents"
```

## 참고

- `FrameEvents`와 `ImageReader_JNI` 로그는 Android 시스템이 출력하는 것으로, 앱 코드에서 완전히 제어하기는 어렵습니다.
- 이 로그들은 일반적으로 무해한 경고이며, 앱 동작에는 영향을 주지 않습니다.
- 디버그 모드에서만 나타나며, 릴리스 빌드에서는 보통 나타나지 않습니다.
- `main.dart`의 `debugPrint` 필터에 이미 추가되어 있어, `debugPrint`를 사용하면 자동으로 필터링됩니다.