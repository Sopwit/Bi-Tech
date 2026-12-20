package com.sopwit.bitech

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.sopwit.bitech.ui.BiTechApp
import com.sopwit.bitech.ui.BiTechTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val store = KnowledgeStore(applicationContext)
        val modelStorage = ModelStorage(applicationContext)
        val imageStore = LibraryImageStore(applicationContext)
        setContent {
            BiTechTheme {
                BiTechApp(store = store, modelStorage = modelStorage, imageStore = imageStore)
            }
        }
    }
}
