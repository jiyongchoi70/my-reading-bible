# JDK 17 설정 가이드

## 1. JDK 17 설치 확인

PowerShell에서 다음 명령어로 확인:
```powershell
java -version
```

## 2. JAVA_HOME 환경 변수 설정 (Windows)

### 방법 A: 시스템 환경 변수 설정 (영구적)

1. Windows 검색에서 "환경 변수" 검색
2. "시스템 환경 변수 편집" 선택
3. "환경 변수" 버튼 클릭
4. "시스템 변수" 섹션에서 "새로 만들기" 클릭
5. 변수 이름: `JAVA_HOME`
6. 변수 값: JDK 설치 경로 (예: `C:\Program Files\Java\jdk-17` 또는 `C:\Program Files\Eclipse Adoptium\jdk-17.0.10+11-hotspot`)
7. "Path" 변수를 선택하고 "편집" 클릭
8. "새로 만들기" 클릭하고 `%JAVA_HOME%\bin` 추가
9. 모든 창에서 "확인" 클릭
10. PowerShell을 재시작

### 방법 B: PowerShell에서 임시 설정 (현재 세션만)

```powershell
$env:JAVA_HOME = "C:\Program Files\Java\jdk-17"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
```

## 3. Cursor/VS Code 설정

### settings.json에 Java 경로 설정

1. Cursor에서 `Ctrl + Shift + P` (또는 `Cmd + Shift + P`)
2. "Preferences: Open User Settings (JSON)" 입력
3. 다음 설정 추가:

```json
{
  "java.jdt.ls.java.home": "C:\\Program Files\\Java\\jdk-17",
  "java.configuration.runtimes": [
    {
      "name": "JavaSE-17",
      "path": "C:\\Program Files\\Java\\jdk-17",
      "default": true
    }
  ]
}
```

**주의**: 실제 JDK 설치 경로로 변경하세요.

## 4. 설치 확인

PowerShell에서:
```powershell
java -version
echo $env:JAVA_HOME
```

출력 예시:
```
java version "17.0.10" 2024-01-16 LTS
Java(TM) SE Runtime Environment (build 17.0.10+11-LTS-240)
Java HotSpot(TM) 64-Bit Server VM (build 17.0.10+11-LTS-240, mixed mode, sharing)
```

## 5. Cursor 재시작

설정 후 Cursor를 완전히 종료하고 다시 시작하세요.
