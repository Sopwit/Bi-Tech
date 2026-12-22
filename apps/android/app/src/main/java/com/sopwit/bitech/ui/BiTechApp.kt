package com.sopwit.bitech.ui

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.view.WindowManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.sopwit.bitech.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Locale

private enum class MainTab(val label: String) {
    HOME("Ana Sayfa"),
    ASSISTANT("Asistan"),
    EMERGENCY("Acil Bilgi"),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BiTechApp(
    store: KnowledgeStore,
    modelStorage: ModelStorage,
    imageStore: LibraryImageStore,
) {
    val prefs = LocalContext.current.getSharedPreferences("bitech_prefs", android.content.Context.MODE_PRIVATE)
    var selectedTab by remember { mutableStateOf(MainTab.HOME) }
    var useAI by remember { mutableStateOf(prefs.getBoolean("local_ai_enabled", true)) }
    var strictGroundedOnly by remember {
        mutableStateOf(
            if (prefs.getBoolean("strict_grounded_only_user_set", false)) {
                prefs.getBoolean("strict_grounded_only", true)
            } else {
                prefs.edit().putBoolean("strict_grounded_only", true).apply()
                true
            },
        )
    }
    var showSettings by remember { mutableStateOf(false) }
    var showLicenses by remember { mutableStateOf(false) }
    var showStories by remember { mutableStateOf(false) }
    var selectedStory by remember { mutableStateOf<Article?>(null) }
    var activeCategoryID by remember { mutableStateOf<String?>(null) }
    var showLibrary by remember { mutableStateOf(false) }
    var selectedArticle by remember { mutableStateOf<Article?>(null) }
    val messages = remember { mutableStateListOf<ChatMessage>() }
    var isGenerating by remember { mutableStateOf(false) }

    // App-root model session state so switching tabs/screens never loses download progress.
    var modelBusy by remember { mutableStateOf(false) }
    var modelDownloadProgress by remember { mutableStateOf<Float?>(null) }
    var modelStatusMessage by remember { mutableStateOf<String?>(null) }
    var installedBytes by remember { mutableStateOf(modelStorage.installedBytes()) }
    var selectedPreset by remember { mutableStateOf(modelStorage.getSelectedPreset()) }
    val appScope = rememberCoroutineScope()
    val hostActivity = LocalContext.current as? Activity

    DisposableEffect(modelDownloadProgress != null) {
        if (modelDownloadProgress != null) {
            hostActivity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        onDispose {
            hostActivity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    val categories by produceState(initialValue = emptyList<LibraryCategory>()) {
        value = withContext(Dispatchers.IO) { runCatching { store.categories() }.getOrDefault(emptyList()) }
    }
    val metadata by produceState(initialValue = emptyMap<String, String>()) {
        value = withContext(Dispatchers.IO) { runCatching { store.databaseMetadata() }.getOrDefault(emptyMap()) }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        when {
                            showLicenses -> "Üçüncü taraf lisansları"
                            showSettings -> "Ayarlar"
                            selectedStory != null -> selectedStory?.title ?: "Okuma"
                            showStories -> "Hikâyeler ve Okuma"
                            selectedArticle != null -> selectedArticle?.title ?: "Kaynak"
                            showLibrary -> "Kütüphane"
                            else -> selectedTab.label
                        },
                    )
                },
                navigationIcon = {
                    if (showLicenses || showSettings || showLibrary || selectedArticle != null || showStories || selectedStory != null) {
                        IconButton(onClick = {
                            when {
                                showLicenses -> showLicenses = false
                                showSettings -> showSettings = false
                                selectedStory != null -> selectedStory = null
                                showStories -> showStories = false
                                selectedArticle != null -> selectedArticle = null
                                showLibrary -> showLibrary = false
                            }
                        }) {
                            Icon(Icons.Default.ArrowBack, contentDescription = "Geri")
                        }
                    }
                },
                actions = {
                    if (!showSettings && !showLicenses && !showLibrary && selectedArticle == null && !showStories && selectedStory == null) {
                        IconButton(onClick = { showSettings = true }) {
                            Icon(Icons.Default.Settings, contentDescription = "Ayarlar")
                        }
                    }
                },
            )
        },
        bottomBar = {
            if (!showSettings && !showLicenses && !showLibrary && selectedArticle == null && !showStories && selectedStory == null) {
                NavigationBar {
                    MainTab.entries.forEach { tab ->
                        NavigationBarItem(
                            selected = selectedTab == tab,
                            onClick = { selectedTab = tab },
                            icon = {
                                Icon(
                                    when (tab) {
                                        MainTab.HOME -> Icons.Default.Home
                                        MainTab.ASSISTANT -> Icons.Default.ChatBubble
                                        MainTab.EMERGENCY -> Icons.Default.MedicalServices
                                    },
                                    contentDescription = tab.label,
                                )
                            },
                            label = { Text(tab.label) },
                        )
                    }
                }
            }
        },
    ) { padding ->
        Box(modifier = Modifier.padding(padding).fillMaxSize()) {
            when {
                showLicenses -> LicensesScreen(imageStore = imageStore)
                showSettings -> SettingsScreen(
                    useAI = useAI,
                    onUseAIChange = {
                        useAI = it
                        prefs.edit().putBoolean("local_ai_enabled", it).apply()
                    },
                    strictGroundedOnly = strictGroundedOnly,
                    onStrictChange = {
                        strictGroundedOnly = it
                        prefs.edit()
                            .putBoolean("strict_grounded_only", it)
                            .putBoolean("strict_grounded_only_user_set", true)
                            .apply()
                    },
                    modelStorage = modelStorage,
                    selectedPreset = selectedPreset,
                    onSelectPreset = {
                        selectedPreset = it
                        modelStorage.setSelectedPreset(it)
                    },
                    installedBytes = installedBytes,
                    modelBusy = modelBusy,
                    downloadProgress = modelDownloadProgress,
                    statusMessage = modelStatusMessage,
                    onDownload = { preset ->
                        if (!modelBusy) {
                            modelBusy = true
                            modelDownloadProgress = 0f
                            modelStatusMessage = "${preset.title} indiriliyor (ekran açık tutulur)..."
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching {
                                        modelStorage.download(preset) { p -> modelDownloadProgress = p }
                                    }.fold(
                                        onSuccess = {
                                            installedBytes = it.bytes
                                            "${preset.title} indirildi ve doğrulandı (${it.sha256.take(12)}…)."
                                        },
                                        onFailure = { it.message ?: "İndirme hatası" },
                                    )
                                }
                                modelDownloadProgress = null
                                modelBusy = false
                            }
                        }
                    },
                    onImport = { uri, preset ->
                        if (!modelBusy) {
                            modelBusy = true
                            modelStatusMessage = "Model kopyalanıyor ve doğrulanıyor..."
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching { modelStorage.install(uri, preset.sha256) }
                                        .fold(
                                            onSuccess = {
                                                modelStorage.setInstalledPreset(preset)
                                                installedBytes = it.bytes
                                                "${preset.title} kuruldu (${it.sha256.take(12)}…)."
                                            },
                                            onFailure = { it.message ?: "Kurulum hatası" },
                                        )
                                }
                                modelBusy = false
                            }
                        }
                    },
                    onVerify = { preset ->
                        if (!modelBusy) {
                            modelBusy = true
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching { modelStorage.verifyInstalledModel(preset.sha256) }
                                        .fold(
                                            onSuccess = { "Doğrulandı: ${it.sha256.take(12)}…" },
                                            onFailure = { it.message ?: "Doğrulama hatası" },
                                        )
                                }
                                modelBusy = false
                            }
                        }
                    },
                    onRemove = {
                        modelStorage.remove()
                        installedBytes = null
                        modelStatusMessage = "Model dosyası kaldırıldı."
                    },
                    metadata = metadata,
                    onOpenLicenses = { showLicenses = true },
                )
                selectedStory != null -> StoryReaderScreen(selectedStory!!)
                showStories -> StoriesListScreen(store = store, onSelectStory = { selectedStory = it })
                selectedArticle != null -> ArticleDetailScreen(selectedArticle!!, imageStore = imageStore)
                showLibrary -> LibraryScreen(
                    store = store,
                    imageStore = imageStore,
                    initialCategoryID = activeCategoryID,
                    onSelectArticle = { selectedArticle = it },
                )
                selectedTab == MainTab.HOME -> HomeScreen(
                    categories = categories.filter { it.parentID == null && it.id != "stories" },
                    onOpenSearch = {
                        activeCategoryID = null
                        showLibrary = true
                    },
                    onSelectCategory = {
                        activeCategoryID = it
                        showLibrary = true
                    },
                    onOpenStories = { showStories = true },
                )
                selectedTab == MainTab.ASSISTANT -> AssistantScreen(
                    useAI = useAI,
                    strictGroundedOnly = strictGroundedOnly,
                    messages = messages,
                    isGenerating = isGenerating,
                    onSetGenerating = { isGenerating = it },
                    store = store,
                    modelStorage = modelStorage,
                    onSelectArticle = { selectedArticle = it },
                )
                selectedTab == MainTab.EMERGENCY -> EmergencyScreen(store = store)
            }
        }
    }
}

@Composable
private fun LibraryAsyncImage(
    title: String,
    imageStore: LibraryImageStore,
    height: Dp,
    cornerRadius: Dp,
    modifier: Modifier = Modifier,
) {
    val bitmap by produceState<Bitmap?>(initialValue = null, title) {
        value = imageStore.loadBitmap(title)
    }
    Box(
        modifier = modifier
            .height(height)
            .clip(RoundedCornerShape(cornerRadius))
            .background(Color(0xFFE5E9E6)),
    ) {
        bitmap?.let {
            Image(
                bitmap = it.asImageBitmap(),
                contentDescription = title,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

@Composable
private fun HomeScreen(
    categories: List<LibraryCategory>,
    onOpenSearch: () -> Unit,
    onSelectCategory: (String) -> Unit,
    onOpenStories: () -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = FieldPalette.Forest),
                shape = RoundedCornerShape(18.dp),
            ) {
                Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Bi-Tech", style = MaterialTheme.typography.headlineSmall, color = Color.White, fontWeight = FontWeight.Bold)
                    Text("Çevrim dışı bilgi, okuma rafı ve acil yönlendirme.", color = Color.White.copy(alpha = 0.88f))
                }
            }
        }
        item {
            OutlinedCard(modifier = Modifier.fillMaxWidth().clickable(onClick = onOpenSearch)) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Search, contentDescription = null)
                    Spacer(Modifier.width(10.dp))
                    Text("Türkçe bilgi ara", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        item {
            Card(
                modifier = Modifier.fillMaxWidth().clickable(onClick = onOpenStories),
                shape = RoundedCornerShape(14.dp),
            ) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.MenuBook, contentDescription = null, tint = FieldPalette.Forest)
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Hikâyeler ve Okuma", fontWeight = FontWeight.SemiBold)
                        Text("Çevrim dışı tam metin okuma rafı (RAG dışı)", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Icon(Icons.Default.ChevronRight, contentDescription = null)
                }
            }
        }
        item {
            Text("Kategoriler", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                categories.chunked(2).forEach { pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                        pair.forEach { cat ->
                            Card(
                                modifier = Modifier.weight(1f).clickable { onSelectCategory(cat.id) },
                                shape = RoundedCornerShape(14.dp),
                            ) {
                                Column(modifier = Modifier.padding(14.dp)) {
                                    Text(cat.name, fontWeight = FontWeight.Medium)
                                    Text("${cat.articleCount} kayıt", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
        }
    }
}

@Composable
private fun StoriesListScreen(store: KnowledgeStore, onSelectStory: (Article) -> Unit) {
    val stories by produceState(initialValue = emptyList<Article>()) {
        value = withContext(Dispatchers.IO) { runCatching { store.stories() }.getOrDefault(emptyList()) }
    }
    LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items(stories, key = { it.id }) { story ->
            Card(modifier = Modifier.fillMaxWidth().clickable { onSelectStory(story) }) {
                Column(modifier = Modifier.padding(14.dp)) {
                    Text(story.title, fontWeight = FontWeight.Medium)
                    Text(story.source, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun StoryReaderScreen(story: Article) {
    LazyColumn(modifier = Modifier.fillMaxSize().padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item { Text(story.title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold) }
        item { Text(story.text, style = MaterialTheme.typography.bodyLarge, lineHeight = MaterialTheme.typography.bodyLarge.lineHeight * 1.25f) }
        item {
            Text("${story.source} · ${story.license}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun LibraryScreen(
    store: KnowledgeStore,
    imageStore: LibraryImageStore,
    initialCategoryID: String?,
    onSelectArticle: (Article) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    var articles by remember { mutableStateOf<List<Article>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var retryToken by remember { mutableStateOf(0) }

    LaunchedEffect(query, initialCategoryID, retryToken) {
        loading = true
        withContext(Dispatchers.IO) {
            runCatching { store.search(query, initialCategoryID, passages = false) }
                .onSuccess {
                    articles = it
                    failed = false
                }
                .onFailure {
                    articles = emptyList()
                    failed = true
                }
        }
        loading = false
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            modifier = Modifier.fillMaxWidth(),
            placeholder = { Text("Türkçe bilgi ara") },
            singleLine = true,
        )
        when {
            loading -> {
                Box(modifier = Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator()
                        Text("Kayıtlar aranıyor...", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
            failed -> {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Kütüphane şu anda açılamıyor", fontWeight = FontWeight.SemiBold)
                        Text("Çevrimdışı bilgi paketi okunamadı. Tekrar deneyebilirsiniz.", style = MaterialTheme.typography.bodySmall)
                        OutlinedButton(onClick = { retryToken += 1 }) { Text("Yeniden dene") }
                    }
                }
            }
            articles.isEmpty() -> {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            if (query.isBlank()) "Bu görünümde kayıt yok" else "\"$query\" için eşleşen kayıt bulunamadı",
                            fontWeight = FontWeight.SemiBold,
                        )
                        Text("Farklı bir anahtar kelime deneyebilirsiniz.", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
            else -> {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(articles, key = { it.id }) { article ->
                        Card(modifier = Modifier.fillMaxWidth().clickable { onSelectArticle(article) }) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                if (imageStore.entry(article.title) != null) {
                                    LibraryAsyncImage(
                                        title = article.title,
                                        imageStore = imageStore,
                                        height = 44.dp,
                                        cornerRadius = 8.dp,
                                        modifier = Modifier.width(44.dp),
                                    )
                                }
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(article.title, fontWeight = FontWeight.Medium)
                                    Text("${article.category} · ${article.source}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ArticleDetailScreen(article: Article, imageStore: LibraryImageStore) {
    val context = LocalContext.current
    val imageEntry = remember(article.title) { imageStore.entry(article.title) }
    LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (imageEntry != null) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    LibraryAsyncImage(
                        title = article.title,
                        imageStore = imageStore,
                        height = 200.dp,
                        cornerRadius = 12.dp,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    val attribution = buildString {
                        append("Görsel: ${imageEntry.license}")
                        imageEntry.author?.let { append(" · $it") }
                    }
                    Text(attribution, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        item { Text(article.text, style = MaterialTheme.typography.bodyLarge) }
        item {
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Kaynak: ${article.source}", style = MaterialTheme.typography.bodySmall)
                    Text("Kategori: ${article.category}", style = MaterialTheme.typography.bodySmall)
                    Text("Lisans: ${article.license}", style = MaterialTheme.typography.bodySmall)
                    val url = article.sourceURL
                    if (url != null && (url.startsWith("https://") || url.startsWith("http://"))) {
                        TextButton(onClick = {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        }) {
                            Text("Kaynağı aç")
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AssistantScreen(
    useAI: Boolean,
    strictGroundedOnly: Boolean,
    messages: MutableList<ChatMessage>,
    isGenerating: Boolean,
    onSetGenerating: (Boolean) -> Unit,
    store: KnowledgeStore,
    modelStorage: ModelStorage,
    onSelectArticle: (Article) -> Unit,
) {
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboardManager.current
    val context = LocalContext.current
    var input by remember { mutableStateOf("") }
    var streamingText by remember { mutableStateOf("") }

    fun send(raw: String, replaceLast: Boolean = false) {
        val term = raw.trim()
        if (isGenerating || term.isEmpty()) return
        if (replaceLast && messages.lastOrNull()?.role == ChatRole.ASSISTANT) {
            messages.removeAt(messages.lastIndex)
        }
        val history = messages.takeLast(4).joinToString("\n") { msg ->
            if (msg.role == ChatRole.USER) "Kullanıcı: ${msg.text.take(120)}"
            else "Asistan: ${(msg.answer?.generatedText ?: msg.text).take(120)}"
        }
        if (!replaceLast) {
            messages.add(ChatMessage(role = ChatRole.USER, text = term))
            input = ""
        }
        streamingText = ""
        onSetGenerating(true)
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                val modelReady = modelStorage.installedBytes() != null && LlamaBridge.isAvailable
                RAGEngine.answer(
                    query = term,
                    useAI = useAI,
                    categoryID = null,
                    strictGroundedOnly = strictGroundedOnly,
                    searchPassages = { q, cat -> store.search(q, cat, passages = true) },
                    approvedCards = { region -> store.approvedEmergencyCards(region) },
                    sectionsForArticle = { articleID -> store.sections(articleID) },
                    guideHeadings = { q -> store.guideHeadings(q) },
                    generateOpen = if (modelReady) {
                        { q, ctx ->
                            val refs = ctx.take(3).joinToString("\n\n") { "Başlık: ${it.title}\n${it.text.take(700)}" }
                            val userPrompt = buildString {
                                if (history.isNotBlank()) append("Önceki sohbet bağlamı:\n$history\n\n")
                                append("Soru: $q")
                                if (refs.isNotBlank()) append("\n\nİlgili yerel kütüphane kaynakları:\n$refs")
                            }
                            LlamaBridge.generate(
                                modelPath = modelStorage.activeModelFile.absolutePath,
                                systemPrompt = "Sen yardımsever, pratik ve net bir Türkçe bilgi asistanısın. Önceki bağlamı yalnızca ilgiliyse kullan. Nasıl yapılır sorularında somut adımlarla tarif et.",
                                userPrompt = userPrompt,
                                maxTokens = 768,
                                onPartial = { partial ->
                                    scope.launch(Dispatchers.Main) { streamingText = partial }
                                },
                            )
                        }
                    } else null,
                    generateGrounded = if (modelReady) {
                        grounded@{ q, evidence ->
                            val sources = evidence.mapIndexed { idx, item ->
                                "[${idx + 1}] ${item.source.title}\n${item.text}"
                            }.joinToString("\n\n")
                            val draft = LlamaBridge.generate(
                                modelPath = modelStorage.activeModelFile.absolutePath,
                                systemPrompt = "Türkçe yanıtla. En fazla iki kısa kaynaklı iddia yaz. Biçim: kaynak_no|Türkçe cümle. Yetersizse 0 yaz.",
                                userPrompt = "Soru: $q\n\nKaynaklar:\n$sources",
                                maxTokens = 180,
                            ) ?: return@grounded null
                            val proposed = ClaimVerifier.citedClaims(draft, evidence) ?: return@grounded null
                            if (proposed.isEmpty()) return@grounded emptyList()
                            val review = proposed.mapIndexed { idx, c ->
                                "${idx + 1}. İddia: ${c.text}\nDayanak: ${c.excerpt.orEmpty()}"
                            }.joinToString("\n\n")
                            val verdict = LlamaBridge.generate(
                                modelPath = modelStorage.activeModelFile.absolutePath,
                                systemPrompt = "Yalnızca her iddia dayanağından açıkça çıkıyorsa EVET, aksi halde HAYIR yaz.",
                                userPrompt = "Soru: $q\n\n$review",
                                maxTokens = 8,
                            ) ?: return@grounded null
                            if (ClaimVerifier.isAffirmativeVerdict(verdict)) proposed else null
                        }
                    } else null,
                )
            }
            streamingText = ""
            messages.add(ChatMessage(role = ChatRole.ASSISTANT, text = result.message, answer = result))
            onSetGenerating(false)
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        LazyColumn(
            modifier = Modifier.weight(1f).fillMaxWidth().padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            items(messages, key = { it.id }) { msg ->
                val isUser = msg.role == ChatRole.USER
                val shareText = msg.answer?.generatedText
                    ?: msg.answer?.guideSections?.takeIf { it.isNotEmpty() }?.joinToString("\n\n") { "${it.title}\n${it.text}" }
                    ?: msg.answer?.claims?.takeIf { it.isNotEmpty() }?.joinToString("\n\n") { it.text }
                    ?: msg.answer?.sources?.firstOrNull()?.let { "${it.title}\n\n${it.text}" }
                    ?: msg.text
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start,
                ) {
                    Card(
                        colors = CardDefaults.cardColors(
                            containerColor = if (isUser) FieldPalette.Forest else FieldPalette.Panel,
                        ),
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = if (isUser) msg.text else shareText,
                                color = if (isUser) Color.White else MaterialTheme.colorScheme.onSurface,
                            )
                            if (!isUser) {
                                Text(msg.text, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                msg.answer?.sources?.firstOrNull()?.let { firstSource ->
                                    if (!msg.answer.guideSections.isEmpty() || msg.answer.kind == AnswerKind.SOURCE_EXCERPT) {
                                        TextButton(onClick = { onSelectArticle(firstSource) }) {
                                            Text("Tam metni aç: ${firstSource.title}")
                                        }
                                    }
                                }
                                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    TextButton(onClick = { clipboard.setText(AnnotatedString(shareText)) }) { Text("Kopyala") }
                                    TextButton(onClick = {
                                        val share = Intent(Intent.ACTION_SEND).apply {
                                            type = "text/plain"
                                            putExtra(Intent.EXTRA_TEXT, shareText)
                                        }
                                        context.startActivity(Intent.createChooser(share, "Paylaş"))
                                    }) { Text("Paylaş") }
                                    if (messages.lastOrNull()?.id == msg.id && !isGenerating) {
                                        val lastUser = messages.lastOrNull { it.role == ChatRole.USER }?.text
                                        if (lastUser != null) {
                                            TextButton(onClick = { send(lastUser, replaceLast = true) }) { Text("Yeniden") }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if (isGenerating) {
                item {
                    Card {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            if (streamingText.isNotBlank()) Text(streamingText)
                            Text("Yanıt hazırlanıyor...", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
        Row(modifier = Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = input,
                onValueChange = { input = it },
                modifier = Modifier.weight(1f),
                placeholder = { Text("Soru yaz") },
                singleLine = false,
                maxLines = 4,
            )
            Spacer(Modifier.width(8.dp))
            if (isGenerating) {
                Button(onClick = { LlamaBridge.abort() }) { Text("Durdur") }
            } else {
                Button(onClick = { send(input) }, enabled = input.isNotBlank()) { Text("Gönder") }
            }
        }
    }
}

@Composable
private fun EmergencyScreen(store: KnowledgeStore) {
    val context = LocalContext.current
    val region = Locale.getDefault().country
    val emergencyEntry = SafetyRouter.emergencyEntryForRegion(region)
    val emergencyNumber = emergencyEntry?.number
    val cards by produceState(initialValue = emptyList<EmergencyCard>()) {
        value = withContext(Dispatchers.IO) {
            if (region.isBlank()) emptyList()
            else runCatching { store.approvedEmergencyCards(region) }.getOrDefault(emptyList())
        }
    }
    LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Card(colors = CardDefaults.cardColors(containerColor = FieldPalette.Emergency)) {
                Row(
                    modifier = Modifier.fillMaxWidth().let { mod ->
                        if (emergencyNumber != null) {
                            mod.clickable {
                                context.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$emergencyNumber")))
                            }
                        } else mod
                    }.padding(18.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Phone, contentDescription = null, tint = Color.White)
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(
                            if (emergencyNumber != null) "$emergencyNumber Acil Çağrı" else "Yerel acil yardım",
                            color = Color.White,
                            fontWeight = FontWeight.Bold,
                        )
                        Text(
                            if (emergencyEntry != null) {
                                "Cihaz bölgesi: ${emergencyEntry.region} (konum doğrulaması değildir)"
                            } else {
                                "Bölge belirlenemedi · Bulunduğunuz yerin acil hizmetine ulaşın"
                            },
                            color = Color.White.copy(alpha = 0.85f),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
        }
        if (cards.isEmpty()) {
            item {
                Card {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text("Onaylı acil durum kartı bulunmuyor", fontWeight = FontWeight.SemiBold)
                        Text(
                            if (emergencyNumber != null) {
                                "Bu bölge için uzman onaylı rehber henüz yayımlanmadı. Acil durumda $emergencyNumber hattını arayın."
                            } else {
                                "Bu bölge için uzman onaylı rehber henüz yayımlanmadı. Acil durumda bulunduğunuz bölgenin yerel acil hizmetine ulaşın."
                            },
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
        } else {
            items(cards, key = { it.id }) { card ->
                Card {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(card.topic, fontWeight = FontWeight.SemiBold)
                        Text(card.text)
                        Text("${card.source} · ${card.reviewedAt}", style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsScreen(
    useAI: Boolean,
    onUseAIChange: (Boolean) -> Unit,
    strictGroundedOnly: Boolean,
    onStrictChange: (Boolean) -> Unit,
    modelStorage: ModelStorage,
    selectedPreset: ModelPreset,
    onSelectPreset: (ModelPreset) -> Unit,
    installedBytes: Long?,
    modelBusy: Boolean,
    downloadProgress: Float?,
    statusMessage: String?,
    onDownload: (ModelPreset) -> Unit,
    onImport: (Uri, ModelPreset) -> Unit,
    onVerify: (ModelPreset) -> Unit,
    onRemove: () -> Unit,
    metadata: Map<String, String>,
    onOpenLicenses: () -> Unit,
) {
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            onImport(uri, selectedPreset)
        }
    }

    LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Card {
                Column(modifier = Modifier.padding(14.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Yerel AI", fontWeight = FontWeight.Medium)
                            Text("Cihazda yanıt üretimini aç/kapat", style = MaterialTheme.typography.bodySmall)
                        }
                        Switch(checked = useAI, onCheckedChange = onUseAIChange)
                    }
                    if (useAI) {
                        HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))
                        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Kaynaklı asistan", fontWeight = FontWeight.Medium)
                                Text(
                                    if (strictGroundedOnly) {
                                        "Yalnızca yerel kaynak ve rehberlere dayalı yanıt verir"
                                    } else {
                                        "Genel sohbet açık · Yanıtlar kütüphane dışı olarak etiketlenir"
                                    },
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                            Switch(checked = strictGroundedOnly, onCheckedChange = onStrictChange)
                        }
                    }
                }
            }
        }
        item {
            Card {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val engineReady = LlamaBridge.isAvailable
                    Text("Yerel model", fontWeight = FontWeight.Medium)
                    Text(
                        when {
                            !engineReady -> "Bu derlemede yerel yapay zekâ motoru yüklü değil. Arama, okuma ve Acil Bilgi çevrimdışı çalışmaya devam eder."
                            installedBytes != null -> "${modelStorage.getInstalledPresetLabel()} ($installedBytes bayt)"
                            else -> "Kurulu değil"
                        },
                        style = MaterialTheme.typography.bodySmall,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ModelPreset.entries.forEach { preset ->
                            FilterChip(
                                selected = selectedPreset == preset,
                                onClick = { if (!modelBusy && engineReady) onSelectPreset(preset) },
                                label = { Text(preset.title.removeSuffix(" Q4_K_M")) },
                            )
                        }
                    }
                    Text(selectedPreset.subtitle, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(
                            enabled = !modelBusy && engineReady,
                            onClick = { onDownload(selectedPreset) },
                        ) { Text("İndir") }
                        OutlinedButton(
                            onClick = { filePicker.launch(arrayOf("*/*")) },
                            enabled = !modelBusy && engineReady,
                        ) { Text(if (installedBytes == null) "GGUF seç" else "Değiştir") }
                        if (installedBytes != null) {
                            OutlinedButton(
                                enabled = !modelBusy,
                                onClick = { onVerify(selectedPreset) },
                            ) { Text("Doğrula") }
                            OutlinedButton(
                                enabled = !modelBusy,
                                onClick = onRemove,
                            ) { Text("Kaldır") }
                        }
                    }
                    downloadProgress?.let { p ->
                        LinearProgressIndicator(progress = { p }, modifier = Modifier.fillMaxWidth())
                    }
                    statusMessage?.let { Text(it, style = MaterialTheme.typography.labelSmall) }
                }
            }
        }
        item {
            Card {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Kütüphane bilgisi", fontWeight = FontWeight.Medium)
                    Text("İçerik sürümü: ${metadata["content_version"] ?: "—"}")
                    Text("Şema sürümü: v${metadata["schema_version"] ?: "—"}")
                }
            }
        }
        item {
            Card(modifier = Modifier.fillMaxWidth().clickable(onClick = onOpenLicenses)) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Üçüncü taraf lisansları", modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                    Icon(Icons.Default.ChevronRight, contentDescription = null)
                }
            }
        }
    }
}

@Composable
private fun LicensesScreen(imageStore: LibraryImageStore) {
    LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Card {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Bi-Tech", fontWeight = FontWeight.SemiBold)
                    Text("GNU GPL v3.0 — github.com/Sopwit/Bi-Tech", style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        item {
            Card {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("llama.cpp (MIT) · Qwen3 1.7B (Apache-2.0)", fontWeight = FontWeight.SemiBold)
                    Text("OpenStax (CC BY-NC-SA 4.0) · Türkçe Vikipedi (CC BY-SA 4.0) · Wikimedia Commons", style = MaterialTheme.typography.bodySmall)
                    if (imageStore.totalEntries > 0) {
                        Text("${imageStore.totalEntries} görsel eşlemesi, ${imageStore.uniqueFiles} tekil dosya", style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
    }
}
