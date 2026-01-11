package my.bible.reading

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // FrameEvents 로그 억제 (시스템 로그는 완전히 억제하기 어려움)
        // 실제로는 adb logcat 필터를 사용하는 것이 더 효과적입니다
        
        // 창 배경색을 흰색으로 명시적으로 설정 (Flutter 시작 전 검은색 방지)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            window.statusBarColor = 0xFF673AB7.toInt() // Colors.deepPurple
            window.navigationBarColor = Color.WHITE // 네비게이션 바도 흰색으로
            
            // 창 배경색을 흰색으로 설정
            window.setBackgroundDrawableResource(android.R.color.white)
            
            // 상태바 아이콘을 밝게 설정
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                WindowCompat.getInsetsController(window, window.decorView).apply {
                    isAppearanceLightStatusBars = false // 어두운 배경이므로 밝은 아이콘
                    isAppearanceLightNavigationBars = true // 밝은 배경이므로 어두운 아이콘
                }
            }
        }
    }
}
