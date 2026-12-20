package com.sopwit.bitech.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object FieldPalette {
    val Forest = Color(0xFF1F4D3F)
    val Mint = Color(0xFF66B89A)
    val Canvas = Color(0xFFF4F6F4)
    val Panel = Color(0xFFFFFFFF)
    val Emergency = Color(0xFFC62828)
}

private val LightColors = lightColorScheme(
    primary = FieldPalette.Forest,
    onPrimary = Color.White,
    secondary = FieldPalette.Mint,
    background = FieldPalette.Canvas,
    surface = FieldPalette.Panel,
)

@Composable
fun BiTechTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = LightColors,
        content = content,
    )
}
