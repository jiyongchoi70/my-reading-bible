$ErrorActionPreference = "SilentlyContinue"

# 필터링할 로그 패턴 목록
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
    "W/FlagRegistrar",
    "W/VideoCapabilities",
    "W/AudioCapabilities",
    "W/ServiceBindIntentUtils",
    "W/libEGL",
    "W/JavaBinder",    
    "E/GoogleApiManager",
    "E/FilePhenotypeFlags",
    "I/PlatformViewsController",
    "I/DynamiteModule",
    "I/SurfaceFlinger",
    "I/ViewRootImp",
    "I/Choreographer",
    "I/OpenGLRenderer",
    "Unable to acquire a buffer item"
)

flutter run 2>&1 | ForEach-Object {
    $line = $_
    $shouldFilter = $false
    
    # 필터 패턴과 일치하는지 확인
    foreach ($pattern in $filterPatterns) {
        if ($line -match $pattern) {
            $shouldFilter = $true
            break
        }
    }
    
    # 필터링되지 않으면 출력
    if (-not $shouldFilter) {
        [Console]::Out.WriteLine($line)
    }
}
