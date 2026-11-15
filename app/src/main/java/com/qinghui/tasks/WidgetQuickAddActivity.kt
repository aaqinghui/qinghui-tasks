package com.qinghui.tasks

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity

class WidgetQuickAddActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(MainActivity.EXTRA_OPEN_QUICK_ADD, true)
            },
        )
        finish()
    }
}
