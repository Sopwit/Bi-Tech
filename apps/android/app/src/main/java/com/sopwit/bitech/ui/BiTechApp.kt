package com.sopwit.bitech.ui

import android.app.Activity
import android.content.Context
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
import androidx.compose.foundation.lazy.rememberLazyListState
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
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Locale

private enum class MainTab(val label: String) {
    HOME("Ana Sayfa"),
    ASSISTANT("Asistan"),
    EMERGENCY("Acil Bilgi"),
}

private enum class ReaderTextSize(val label: String, val scale: Float) {
    COMPACT("Küçük", 0.9f),
    REGULAR("Orta", 1.0f),
    LARGE("Büyük", 1.2f),
}

private enum class ReaderTheme(val label: String, val paper: Color, val ink: Color) {
    SYSTEM("Sistem", Color.Unspecified, Color.Unspecified),
    WARM("Sıcak kâğıt", Color(0xFFFAF0DE), Color(0xFF3B2B1F)),
    NIGHT("Gece", Color(0xFF171C21), Color(0xFFE8EBED)),
}

private data class ArticleRoute(
    val articleID: Long,
    val title: String,
    val sourcePassage: PassageEvidence? = null,
    val sourceExcerpt: String? = null,
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BiTechApp(
    store: KnowledgeStore,
    modelStorage: ModelStorage,
    imageStore: LibraryImageStore,
) {
    val context = LocalContext.current
    val prefs = context.getSharedPreferences("bitech_prefs", Context.MODE_PRIVATE)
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
    var userSelectedRegion by remember {
        mutableStateOf(prefs.getString("selected_emergency_region", "")?.takeIf { it.isNotBlank() })
    }
    var showSettings by remember { mutableStateOf(false) }
    var showLicenses by remember { mutableStateOf(false) }
    var showStories by remember { mutableStateOf(false) }
    var selectedStory by remember { mutableStateOf<Article?>(null) }
    var activeCategoryID by remember { mutableStateOf<String?>(null) }
    var showLibrary by remember { mutableStateOf(false) }
    var selectedArticleRoute by remember { mutableStateOf<ArticleRoute?>(null) }

    // App-root Assistant session state so switching tabs or opening Settings never
    // orphans a coroutine or leaves isGenerating locked true.
    val messages = remember { mutableStateListOf<ChatMessage>() }
    var isGenerating by remember { mutableStateOf(false) }
    var streamingText by remember { mutableStateOf("") }
    var activeAssistantJob by remember { mutableStateOf<Job?>(null) }
    var generationToken by remember { mutableStateOf(0L) }

    // App-root model session state so switching tabs/screens never loses download progress.
    var modelBusy by remember { mutableStateOf(false) }
    var modelDownloadProgress by remember { mutableStateOf<Float?>(null) }
    var modelStatusMessage by remember { mutableStateOf<String?>(null) }
    var installedBytes by remember { mutableStateOf(modelStorage.installedBytes()) }
    var installedLabel by remember { mutableStateOf(modelStorage.getInstalledPresetLabel()) }
    var selectedPreset by remember { mutableStateOf(modelStorage.getSelectedPreset()) }
    val appScope = rememberCoroutineScope()
    val hostActivity = context as? Activity

    DisposableEffect(modelDownloadProgress != null) {
        if (modelDownloadProgress != null) {
            hostActivity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        onDispose {
            hostActivity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    fun stopAssistantGeneration() {
        generationToken += 1
        LlamaBridge.abort()
        activeAssistantJob?.cancel()
        activeAssistantJob = null
        streamingText = ""
        isGenerating = false
    }

    fun sendAssistantQuery(raw: String, replaceLast: Boolean = false) {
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
        }
        val runToken = generationToken + 1
        generationToken = runToken
        streamingText = ""
        isGenerating = true

        val job = appScope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    val modelReady = modelStorage.installedBytes() != null && LlamaBridge.isAvailable
                    RAGEngine.answer(
                        query = term,
                        useAI = useAI,
                        categoryID = null,
                        strictGroundedOnly = strictGroundedOnly,
                        selectedRegion = userSelectedRegion,
                        searchPassages = { q, cat -> store.search(q, cat, passages = true) },
                        approvedCards = { region -> store.approvedEmergencyCards(region) },
                        sectionsForArticle = { articleID -> store.sections(articleID) },
                        guideHeadings = { q -> store.guideHeadings(q) },
                        verifyClaims = { passages -> store.verifiedClaims(passages) },
                        generateOpen = if (modelReady) {
                            { q, ctx ->
                                val refs = ctx.take(3).joinToString("\n\n") { "Başlık: ${it.title}\n${it.text.take(700)}" }
                                val userPrompt = buildString {
                                    if (history.isNotBlank()) append("Önceki sohbet bağlamı:\n$history\n\n")
                                    append("Soru: $q")
                                    if (refs.isNotBlank()) append("\n\nİlgili yerel kütüphane kaynakları:\n$refs")
                                }
                                runCatching {
                                    modelStorage.withActiveModelLock { modelFile ->
                                        LlamaBridge.generate(
                                            modelPath = modelFile.absolutePath,
                                            systemPrompt = "Sen yardımsever, pratik ve net bir Türkçe bilgi asistanısın. Önceki bağlamı yalnızca ilgiliyse kullan. Nasıl yapılır sorularında somut adımlarla tarif et.",
                                            userPrompt = userPrompt,
                                            maxTokens = 768,
                                            onPartial = { partial ->
                                                appScope.launch(Dispatchers.Main) {
                                                    if (generationToken == runToken && isGenerating) {
                                                        streamingText = partial
                                                    }
                                                }
                                            },
                                        )
                                    }
                                }.getOrNull()
                            }
                        } else null,
                        generateGrounded = if (modelReady) {
                            grounded@{ q, evidence ->
                                runCatching {
                                    modelStorage.withActiveModelLock { modelFile ->
                                        val sources = evidence.mapIndexed { idx, item ->
                                            "[${idx + 1}] ${item.source.title}\n${item.text}"
                                        }.joinToString("\n\n")
                                        val draft = LlamaBridge.generate(
                                            modelPath = modelFile.absolutePath,
                                            systemPrompt = "Türkçe yanıtla. En fazla iki kısa kaynaklı iddia yaz. Biçim: kaynak_no|Türkçe cümle. Yetersizse 0 yaz.",
                                            userPrompt = "Soru: $q\n\nKaynaklar:\n$sources",
                                            maxTokens = 180,
                                        ) ?: return@withActiveModelLock null
                                        val proposed = ClaimVerifier.citedClaims(draft, evidence) ?: return@withActiveModelLock null
                                        if (proposed.isEmpty()) return@withActiveModelLock emptyList()
                                        val review = proposed.mapIndexed { idx, c ->
                                            "${idx + 1}. İddia: ${c.text}\nDayanak: ${c.excerpt.orEmpty()}"
                                        }.joinToString("\n\n")
                                        val verdict = LlamaBridge.generate(
                                            modelPath = modelFile.absolutePath,
                                            systemPrompt = "Yalnızca her iddia dayanağından açıkça çıkıyorsa EVET, aksi halde HAYIR yaz.",
                                            userPrompt = "Soru: $q\n\n$review",
                                            maxTokens = 8,
                                        ) ?: return@withActiveModelLock null
                                        if (ClaimVerifier.isAffirmativeVerdict(verdict)) proposed else null
                                    }
                                }.getOrNull()
                            }
                        } else null,
                    )
                }
                if (generationToken == runToken) {
                    messages.add(ChatMessage(role = ChatRole.ASSISTANT, text = result.message, answer = result))
                }
            } catch (_: CancellationException) {
                // Intentionally cancelled; do not append partial/stale output.
            } catch (_: Throwable) {
                if (generationToken == runToken) {
                    val errAnswer = Answer(
                        kind = AnswerKind.UNAVAILABLE,
                        message = "Yanıt oluşturulurken bir hata oluştu. Tekrar deneyebilirsiniz.",
                        sources = emptyList(),
                    )
                    messages.add(ChatMessage(role = ChatRole.ASSISTANT, text = errAnswer.message, answer = errAnswer))
                }
            } finally {
                if (generationToken == runToken) {
                    streamingText = ""
                    isGenerating = false
                    activeAssistantJob = null
                }
            }
        }
        activeAssistantJob = job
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
                            selectedArticleRoute != null -> selectedArticleRoute?.title ?: "Kaynak"
                            showLibrary -> "Kütüphane"
                            else -> selectedTab.label
                        },
                    )
                },
                navigationIcon = {
                    if (showLicenses || showSettings || showLibrary || selectedArticleRoute != null || showStories || selectedStory != null) {
                        IconButton(onClick = {
                            when {
                                showLicenses -> showLicenses = false
                                showSettings -> showSettings = false
                                selectedStory != null -> selectedStory = null
                                showStories -> showStories = false
                                selectedArticleRoute != null -> selectedArticleRoute = null
                                showLibrary -> showLibrary = false
                            }
                        }) {
                            Icon(Icons.Default.ArrowBack, contentDescription = "Geri")
                        }
                    }
                },
                actions = {
                    if (!showSettings && !showLicenses && !showLibrary && selectedArticleRoute == null && !showStories && selectedStory == null) {
                        IconButton(onClick = { showSettings = true }) {
                            Icon(Icons.Default.Settings, contentDescription = "Ayarlar")
                        }
                    }
                },
            )
        },
        bottomBar = {
            if (!showSettings && !showLicenses && !showLibrary && selectedArticleRoute == null && !showStories && selectedStory == null) {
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
                    userSelectedRegion = userSelectedRegion,
                    onSelectRegion = { region ->
                        userSelectedRegion = region
                        val editor = prefs.edit()
                        if (region.isNullOrBlank()) editor.remove("selected_emergency_region")
                        else editor.putString("selected_emergency_region", region)
                        editor.apply()
                    },
                    modelStorage = modelStorage,
                    selectedPreset = selectedPreset,
                    onSelectPreset = {
                        selectedPreset = it
                        modelStorage.setSelectedPreset(it)
                    },
                    installedBytes = installedBytes,
                    installedLabel = installedLabel,
                    modelBusy = modelBusy,
                    downloadProgress = modelDownloadProgress,
                    statusMessage = modelStatusMessage,
                    onDownload = { preset ->
                        if (!modelBusy) {
                            modelBusy = true
                            modelDownloadProgress = 0f
                            val resumable = modelStorage.partialBytes(preset)
                            modelStatusMessage = if (resumable > 0L) {
                                "${preset.title} indirmeye devam ediliyor (${resumable / (1024 * 1024)} MB kayıtlı)..."
                            } else {
                                "${preset.title} indiriliyor (ekran açık tutulur)..."
                            }
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching {
                                        modelStorage.download(preset) { p -> modelDownloadProgress = p }
                                    }.fold(
                                        onSuccess = {
                                            installedBytes = it.bytes
                                            installedLabel = modelStorage.getInstalledPresetLabel()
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
                    onPauseDownload = {
                        modelStorage.cancelDownload()
                    },
                    onImport = { uri, preset ->
                        if (!modelBusy) {
                            stopAssistantGeneration()
                            modelBusy = true
                            modelStatusMessage = "Model kopyalanıyor ve doğrulanıyor..."
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching { modelStorage.install(uri, preset.sha256) }
                                        .fold(
                                            onSuccess = {
                                                installedBytes = it.bytes
                                                installedLabel = modelStorage.getInstalledPresetLabel()
                                                "${it.preset?.title ?: preset.title} kuruldu (${it.sha256.take(12)}…)."
                                            },
                                            onFailure = { it.message ?: "Kurulum hatası" },
                                        )
                                }
                                modelBusy = false
                            }
                        }
                    },
                    onVerify = {
                        if (!modelBusy) {
                            modelBusy = true
                            appScope.launch {
                                modelStatusMessage = withContext(Dispatchers.IO) {
                                    runCatching { modelStorage.verifyInstalledModel() }
                                        .fold(
                                            onSuccess = {
                                                installedLabel = modelStorage.getInstalledPresetLabel()
                                                "Doğrulandı (${it.preset?.title ?: "Yerel model"}): ${it.sha256.take(12)}…"
                                            },
                                            onFailure = { it.message ?: "Doğrulama hatası" },
                                        )
                                }
                                modelBusy = false
                            }
                        }
                    },
                    onRemove = {
                        stopAssistantGeneration()
                        modelStorage.remove()
                        installedBytes = null
                        installedLabel = modelStorage.getInstalledPresetLabel()
                        modelStatusMessage = "Model dosyası kaldırıldı."
                    },
                    metadata = metadata,
                    onOpenLicenses = { showLicenses = true },
                )
                selectedStory != null -> StoryReaderScreen(selectedStory!!)
                showStories -> StoriesListScreen(store = store, onSelectStory = { selectedStory = it })
                selectedArticleRoute != null -> ArticleDetailScreen(
                    route = selectedArticleRoute!!,
                    store = store,
                    imageStore = imageStore,
                )
                showLibrary -> LibraryScreen(
                    store = store,
                    imageStore = imageStore,
                    initialCategoryID = activeCategoryID,
                    onSelectArticle = { article ->
                        selectedArticleRoute = ArticleRoute(
                            articleID = article.articleID,
                            title = article.title,
                        )
                    },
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
                    messages = messages,
                    isGenerating = isGenerating,
                    streamingText = streamingText,
                    onSend = { query, replaceLast -> sendAssistantQuery(query, replaceLast) },
                    onStop = { stopAssistantGeneration() },
                    onOpenFullArticle = { source ->
                        selectedArticleRoute = ArticleRoute(
                            articleID = source.articleID,
                            title = source.title,
                            sourcePassage = source.passage,
                            sourceExcerpt = if (source.passage != null) source.text else null,
                        )
                    },
                )
                selectedTab == MainTab.EMERGENCY -> EmergencyScreen(
                    store = store,
                    userSelectedRegion = userSelectedRegion,
                )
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
    var stories by remember { mutableStateOf<List<Article>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var retryToken by remember { mutableStateOf(0) }

    LaunchedEffect(retryToken) {
        loading = true
        withContext(Dispatchers.IO) {
            runCatching { store.stories() }
                .onSuccess {
                    stories = it
                    failed = false
                }
                .onFailure {
                    stories = emptyList()
                    failed = true
                }
        }
        loading = false
    }

    val filtered = remember(stories, query) {
        val term = query.trim().lowercase(Locale("tr", "TR"))
        if (term.isEmpty()) stories
        else stories.filter {
            it.title.lowercase(Locale("tr", "TR")).contains(term) ||
                it.source.lowercase(Locale("tr", "TR")).contains(term)
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            modifier = Modifier.fillMaxWidth(),
            placeholder = { Text("Başlık veya tür ara") },
            singleLine = true,
        )
        when {
            loading -> {
                Box(modifier = Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        CircularProgressIndicator()
                        Text("Okumalar yükleniyor...", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
            failed -> {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Okumalar açılamadı", fontWeight = FontWeight.SemiBold)
                        Text("Çevrimdışı okuma rafı yüklenirken bir hata oluştu.", style = MaterialTheme.typography.bodySmall)
                        OutlinedButton(onClick = { retryToken += 1 }) { Text("Yeniden dene") }
                    }
                }
            }
            filtered.isEmpty() -> {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            if (stories.isEmpty()) "Henüz okuma yok" else "\"$query\" için eşleşen okuma bulunamadı",
                            fontWeight = FontWeight.SemiBold,
                        )
                        Text("Farklı bir başlık veya tür deneyebilirsiniz.", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
            else -> {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(filtered, key = { it.id }) { story ->
                        val wordCount = remember(story.text) {
                            story.text.split(Regex("\\s+")).count { it.isNotBlank() }
                        }
                        val minutes = ((wordCount + 219) / 220).coerceAtLeast(1)
                        Card(modifier = Modifier.fillMaxWidth().clickable { onSelectStory(story) }) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(story.title, fontWeight = FontWeight.Medium)
                                Text("Yaklaşık $minutes dk · ${story.source}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StoryReaderScreen(story: Article) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("bitech_reader_prefs", Context.MODE_PRIVATE) }
    val paragraphs = remember(story.text) {
        story.text.split("\n\n").map { it.trim() }.filter { it.isNotEmpty() }
    }
    val positionKey = remember(story) { "reader.position.${story.articleID}.${story.revision}" }
    var textSize by remember {
        val saved = prefs.getString("reader.textSize", ReaderTextSize.REGULAR.name)
        mutableStateOf(ReaderTextSize.entries.firstOrNull { it.name == saved } ?: ReaderTextSize.REGULAR)
    }
    var theme by remember {
        val saved = prefs.getString("reader.theme", ReaderTheme.SYSTEM.name)
        mutableStateOf(ReaderTheme.entries.firstOrNull { it.name == saved } ?: ReaderTheme.SYSTEM)
    }
    val savedIndex = remember(positionKey) { prefs.getInt(positionKey, 0).coerceIn(0, (paragraphs.size - 1).coerceAtLeast(0)) }
    val listState = rememberLazyListState(initialFirstVisibleItemIndex = savedIndex)

    LaunchedEffect(listState.firstVisibleItemIndex) {
        prefs.edit().putInt(positionKey, listState.firstVisibleItemIndex).apply()
    }

    val backgroundColor = if (theme == ReaderTheme.SYSTEM) MaterialTheme.colorScheme.background else theme.paper
    val inkColor = if (theme == ReaderTheme.SYSTEM) MaterialTheme.colorScheme.onBackground else theme.ink
    val secondaryInk = inkColor.copy(alpha = 0.72f)

    Column(modifier = Modifier.fillMaxSize().background(backgroundColor)) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            ReaderTextSize.entries.forEach { option ->
                FilterChip(
                    selected = textSize == option,
                    onClick = {
                        textSize = option
                        prefs.edit().putString("reader.textSize", option.name).apply()
                    },
                    label = { Text(option.label) },
                )
            }
            Spacer(Modifier.weight(1f))
            ReaderTheme.entries.forEach { option ->
                FilterChip(
                    selected = theme == option,
                    onClick = {
                        theme = option
                        prefs.edit().putString("reader.theme", option.name).apply()
                    },
                    label = { Text(option.label.take(1)) },
                )
            }
        }
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().padding(horizontal = 18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            contentPadding = PaddingValues(top = 12.dp, bottom = 36.dp),
        ) {
            item {
                Text(
                    story.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = inkColor,
                )
            }
            items(paragraphs.size) { index ->
                Text(
                    paragraphs[index],
                    style = MaterialTheme.typography.bodyLarge.copy(
                        fontSize = MaterialTheme.typography.bodyLarge.fontSize * textSize.scale,
                        lineHeight = MaterialTheme.typography.bodyLarge.lineHeight * textSize.scale * 1.25f,
                    ),
                    color = inkColor,
                )
            }
            item {
                Text(
                    "${story.source} · ${story.license}",
                    style = MaterialTheme.typography.labelSmall,
                    color = secondaryInk,
                )
            }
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
private fun ArticleDetailScreen(
    route: ArticleRoute,
    store: KnowledgeStore,
    imageStore: LibraryImageStore,
) {
    val context = LocalContext.current
    var article by remember(route.articleID) { mutableStateOf<Article?>(null) }
    var loading by remember(route.articleID) { mutableStateOf(true) }
    var failed by remember(route.articleID) { mutableStateOf(false) }
    var retryToken by remember(route.articleID) { mutableStateOf(0) }

    LaunchedEffect(route.articleID, retryToken) {
        loading = true
        failed = false
        withContext(Dispatchers.IO) {
            runCatching { store.article(route.articleID) }
                .onSuccess { loaded ->
                    article = loaded
                    failed = false
                }
                .onFailure {
                    article = null
                    failed = true
                }
        }
        loading = false
    }

    when {
        loading -> {
            Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    CircularProgressIndicator()
                    Text("Tam metin yükleniyor...", style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        failed -> {
            Box(modifier = Modifier.fillMaxSize().padding(16.dp)) {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Kayıt açılamadı", fontWeight = FontWeight.SemiBold)
                        Text("Yerel bilgi paketinden tam metin yüklenemedi. Tekrar deneyebilirsiniz.", style = MaterialTheme.typography.bodySmall)
                        OutlinedButton(onClick = { retryToken += 1 }) { Text("Yeniden dene") }
                    }
                }
            }
        }
        article == null -> {
            Box(modifier = Modifier.fillMaxSize().padding(16.dp)) {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Kayıt bulunamadı", fontWeight = FontWeight.SemiBold)
                        Text("Bu makale yerel bilgi paketinde mevcut değil.", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
        else -> {
            val fullArticle = article!!
            val imageEntry = remember(fullArticle.title) { imageStore.entry(fullArticle.title) }
            LazyColumn(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (route.sourcePassage != null) {
                    item {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = FieldPalette.Panel),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(
                                    "Asistan kaynağı · ${route.sourcePassage.section}",
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.SemiBold,
                                )
                                route.sourceExcerpt?.takeIf { it.isNotBlank() }?.let { excerpt ->
                                    Text(excerpt, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    }
                }
                if (imageEntry != null) {
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            LibraryAsyncImage(
                                title = fullArticle.title,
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
                item { Text(fullArticle.text, style = MaterialTheme.typography.bodyLarge) }
                item {
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Kaynak: ${fullArticle.source}", style = MaterialTheme.typography.bodySmall)
                            Text("Kategori: ${fullArticle.category}", style = MaterialTheme.typography.bodySmall)
                            Text("Lisans: ${fullArticle.license}", style = MaterialTheme.typography.bodySmall)
                            val url = fullArticle.sourceURL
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
    }
}

@Composable
private fun AssistantScreen(
    messages: List<ChatMessage>,
    isGenerating: Boolean,
    streamingText: String,
    onSend: (String, Boolean) -> Unit,
    onStop: () -> Unit,
    onOpenFullArticle: (Article) -> Unit,
) {
    val clipboard = LocalClipboardManager.current
    val context = LocalContext.current
    var input by remember { mutableStateOf("") }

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
                                        TextButton(onClick = { onOpenFullArticle(firstSource) }) {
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
                                            TextButton(onClick = { onSend(lastUser, true) }) { Text("Yeniden") }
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
                Button(onClick = onStop) { Text("Durdur") }
            } else {
                Button(
                    onClick = {
                        val term = input.trim()
                        if (term.isNotEmpty()) {
                            input = ""
                            onSend(term, false)
                        }
                    },
                    enabled = input.isNotBlank(),
                ) { Text("Gönder") }
            }
        }
    }
}

@Composable
private fun EmergencyScreen(
    store: KnowledgeStore,
    userSelectedRegion: String?,
) {
    val context = LocalContext.current
    val deviceRegion = Locale.getDefault().country
    val effectiveRegion = userSelectedRegion?.takeIf { it.isNotBlank() } ?: deviceRegion
    val emergencyEntry = SafetyRouter.emergencyEntryForRegion(effectiveRegion)
    val emergencyNumber = emergencyEntry?.number
    val cards by produceState(initialValue = emptyList<EmergencyCard>(), effectiveRegion) {
        value = withContext(Dispatchers.IO) {
            if (effectiveRegion.isBlank()) emptyList()
            else runCatching { store.approvedEmergencyCards(effectiveRegion) }.getOrDefault(emptyList())
        }
    }
    val directories by produceState(initialValue = emptyList<Article>()) {
        value = withContext(Dispatchers.IO) {
            runCatching { store.officialDirectories() }.getOrDefault(emptyList())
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
                            when {
                                !userSelectedRegion.isNullOrBlank() && emergencyEntry != null ->
                                    "Seçili bölge: ${emergencyEntry.region} (konum doğrulaması değildir)"
                                emergencyEntry != null ->
                                    "Cihaz bölgesi: ${emergencyEntry.region} (konum doğrulaması değildir)"
                                else ->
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
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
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
            if (directories.isNotEmpty()) {
                item {
                    Text("Çevrimdışı resmî kurum dizini", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                }
                items(directories, key = { it.id }) { dir ->
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(dir.title, fontWeight = FontWeight.SemiBold)
                            Text(dir.text, style = MaterialTheme.typography.bodySmall)
                            Text("Kaynak: ${dir.source}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            val url = dir.sourceURL
                            if (url != null && url.startsWith("https://")) {
                                TextButton(onClick = {
                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                }) {
                                    Text("Resmî sayfayı aç")
                                }
                            }
                        }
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
    userSelectedRegion: String?,
    onSelectRegion: (String?) -> Unit,
    modelStorage: ModelStorage,
    selectedPreset: ModelPreset,
    onSelectPreset: (ModelPreset) -> Unit,
    installedBytes: Long?,
    installedLabel: String,
    modelBusy: Boolean,
    downloadProgress: Float?,
    statusMessage: String?,
    onDownload: (ModelPreset) -> Unit,
    onPauseDownload: () -> Unit,
    onImport: (Uri, ModelPreset) -> Unit,
    onVerify: () -> Unit,
    onRemove: () -> Unit,
    metadata: Map<String, String>,
    onOpenLicenses: () -> Unit,
) {
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            onImport(uri, selectedPreset)
        }
    }
    val regionChoices = listOf(null to "Cihaz bölgesi", "TR" to "TR", "US" to "US", "GB" to "GB", "DE" to "DE")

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
                    Text("Acil yardım bölgesi", fontWeight = FontWeight.Medium)
                    Text(
                        "Seçili bölge fiziksel konum doğrulaması değildir; yalnızca acil çağrı yönlendirmesinde kullanılır.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        regionChoices.forEach { (code, label) ->
                            FilterChip(
                                selected = userSelectedRegion == code,
                                onClick = { onSelectRegion(code) },
                                label = { Text(label) },
                            )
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
                            installedBytes != null -> "$installedLabel ($installedBytes bayt)"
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
                        if (downloadProgress != null) {
                            OutlinedButton(onClick = onPauseDownload) { Text("Duraklat") }
                        } else {
                            Button(
                                enabled = !modelBusy && engineReady,
                                onClick = { onDownload(selectedPreset) },
                            ) {
                                Text(if (modelStorage.partialBytes(selectedPreset) > 0L) "Devam et" else "İndir")
                            }
                        }
                        OutlinedButton(
                            onClick = { filePicker.launch(arrayOf("*/*")) },
                            enabled = !modelBusy && engineReady,
                        ) { Text(if (installedBytes == null) "GGUF seç" else "Değiştir") }
                        if (installedBytes != null) {
                            OutlinedButton(
                                enabled = !modelBusy,
                                onClick = onVerify,
                            ) { Text("Doğrula") }
                            OutlinedButton(
                                enabled = !modelBusy,
                                onClick = onRemove,
                            ) { Text("Kaldır") }
                        }
                    }
                    downloadProgress?.let { p ->
                        LinearProgressIndicator(progress = { p }, modifier = Modifier.fillMaxWidth())
                        Text("Ön plan indirmesi · Ekran açık tutulur · İptal halinde kısmi dosya korunur.", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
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
