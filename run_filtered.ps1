$ErrorActionPreference = "Continue"

Write-Host "Flutter 필터링 실행 스크립트 시작...  .\run_filtered.ps1 " -ForegroundColor Green

$filterPatterns = @(
    "FrameEvents",
    "ImageReader_JNI",
    "updateAcquireFence",
    "nativeRelease",
    "HTTPLog",
    "PrewarmService",
    "canOpenAppGmsgHandler",
    "dFromParcel",
    "D/CompatibilityChangeReporter",
    "D/InputManager",
    "D/FlutterJNI",
    "D/InputTransport",
    "D/InputDispatcher",
    "D/InputMethodManager",
    "D/SessionLifecycleClient",
    "D/SessionLifecycleService",
    "D/Choreographer",
    "D/OpenGLRenderer",
    "D/AAudioStream",
    "D/AAudio",
    "E/BufferQueueProducer",
    "I/TRuntime.CctTransportBackend",
    "I/chromium",
    "I/SurfaceView",
    "I/MediaCodec",
    "I/MediaCodecList",
    "I/DecorView",
    "I/PlayCore",
    "I/ACodec",
    "W/y.bible.readin",    
    "W/FlagRegistrar",
    "W/VideoCapabilities",
    "W/AudioCapabilities",
    "W/GoogleApiManager",
    "W/ServiceBindIntentUtils",
    "W/libEGL",
    "W/JavaBinder",   
    "W/InputMethodManager"
    "W/Choreographer",
    "W/OpenGLRenderer",
    "W/System",
    "W/Ads",
    "E/GoogleApiManager",
    "E/FilePhenotypeFlags",
    "W/FlutterJNI",
    "I/PlatformViewsController",
    "I/CameraManagerGlobal",
    "I/DynamiteModule",
    "I/SurfaceFlinger",
    "I/ViewRootImp",
    "I/Choreographer",
    "I/OpenGLRenderer",
    "I/Ads",
    "I/y.bible.readin",
    "I/FlutterWorkExecutor",
    "I/cr_WVCFactoryProvider",
    "V/DynamiteModule",
    "Unable to acquire a buffer item"
)

try {
    Write-Host "Flutter 실행 중..." -ForegroundColor Yellow
    flutter run 2>&1 | ForEach-Object {
        $line = $_
        $shouldFilter = $false
        
        foreach ($pattern in $filterPatterns) {
            if ($line -match $pattern) {
                $shouldFilter = $true
                break
            }
        }
        
        if (-not $shouldFilter) {
            Write-Output $line
        }
    }
} catch {
    Write-Host "오류 발생: $_" -ForegroundColor Red
    exit 1
}
