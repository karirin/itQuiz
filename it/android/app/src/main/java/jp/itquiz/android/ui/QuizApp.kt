package jp.itquiz.android.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import jp.itquiz.android.QuizViewModel
import jp.itquiz.android.R
import jp.itquiz.android.data.*
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private val Forest = Color(0xFF236246)
private val Ink = Color(0xFF22382D)
private val Muted = Color(0xFF64736B)
private val Paper = Color(0xFFF6F5F0)
private val Mint = Color(0xFFE6F0E8)
private val Gold = Color(0xFFF2D895)
private val Clay = Color(0xFF9C4637)
private val Shape = RoundedCornerShape(24.dp)

@Composable
fun QuizApp(viewModel: QuizViewModel) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var confirmExit by rememberSaveable { mutableStateOf(false) }
    val visible = state.learning?.visible
    MaterialTheme(colorScheme = lightColorScheme(
        primary = Forest, onPrimary = Color.White, primaryContainer = Mint,
        background = Paper, surface = Color.White, onSurface = Ink,
        onBackground = Ink, secondary = Forest, secondaryContainer = Mint,
        onSecondaryContainer = Forest, error = Clay,
    )) {
        BackHandler(enabled = visible != null) {
            if (!state.busy && state.error == null) {
                if (visible?.completed == true) viewModel.home() else confirmExit = true
            }
        }
        Scaffold(containerColor = Paper, topBar = {
            Row(
                Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 20.dp, vertical = 14.dp),
                horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically,
            ) {
                Column {
                    Text("IT QUIZ", color = Forest, fontWeight = FontWeight.Black, letterSpacing = 3.sp, fontSize = 19.sp)
                    Text("学びの冒険", color = Muted, style = MaterialTheme.typography.labelSmall)
                }
                if (visible == null) Badge("この端末に保存")
                else TextButton(onClick = { if (visible.completed) viewModel.home() else confirmExit = true }, enabled = !state.busy) {
                    Text(if (visible.completed) "ホーム" else "中断する")
                }
            }
        }) { padding ->
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.TopCenter) {
                val learning = state.learning
                if (learning == null) {
                    Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
                        if (state.busy) CircularProgressIndicator()
                        Text(if (state.busy) "学びの準備をしています…" else "記録を読み込めませんでした")
                    }
                } else {
                    val enabled = !state.busy && state.error == null
                    when {
                        visible == null -> HomeScreen(learning, enabled, viewModel::start, viewModel::open)
                        visible.completed -> ResultScreen(visible, enabled, viewModel::home)
                        else -> QuizScreen(visible, enabled,
                            onAnswer = { viewModel.answer(visible.session.id, visible.session.currentOrdinal, it) },
                            onNext = { viewModel.next(visible.session.id, visible.session.currentOrdinal) })
                    }
                }
                if (state.busy && learning != null) LinearProgressIndicator(Modifier.fillMaxWidth().align(Alignment.TopCenter))
            }
        }
        if (confirmExit) AlertDialog(
            onDismissRequest = { confirmExit = false },
            title = { Text("演習を中断しますか？") },
            text = { Text("回答と現在の問題は保存されています。ホームの「続きから」から再開できます。") },
            confirmButton = { TextButton(onClick = { confirmExit = false; viewModel.home() }, enabled = !state.busy) { Text("中断してホームへ") } },
            dismissButton = { TextButton(onClick = { confirmExit = false }) { Text("演習を続ける") } },
        )
        state.error?.let { error ->
            AlertDialog(onDismissRequest = {}, title = { Text("記録を確認してください") }, text = { Text(error) },
                confirmButton = { TextButton(onClick = viewModel::initialize, enabled = !state.busy) { Text("再読み込み") } })
        }
    }
}

@Composable
private fun HomeScreen(state: LearningState, enabled: Boolean, onStart: (QuizCategory, Int) -> Unit, onOpen: (String) -> Unit) {
    var count by rememberSaveable { mutableIntStateOf(5) }
    Column(
        Modifier.widthIn(max = 680.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp).testTag("home"),
        verticalArrangement = Arrangement.spacedBy(22.dp),
    ) {
        Surface(color = Forest, shape = Shape) {
            Row(Modifier.fillMaxWidth().padding(22.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("小さな一歩が、力になる。", color = Gold, style = MaterialTheme.typography.labelMedium)
                    Text("学びの旅を、\nつづけよう。", color = Color.White, fontSize = 27.sp, lineHeight = 37.sp, fontWeight = FontWeight.Bold)
                    Text("今日も、ひとつ新しい知識を。", color = Color(0xFFDCEBE0), style = MaterialTheme.typography.bodySmall)
                }
                Image(painterResource(R.drawable.moss_slime), contentDescription = null, modifier = Modifier.size(102.dp))
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Stat("回答した問題", "${state.answerCount} 問", Modifier.weight(1f))
            Stat("正解した問題", "${state.correctCount} 問", Modifier.weight(1f))
            Stat("完了した演習", "${state.history.size} 回", Modifier.weight(1f))
        }
        state.active?.let { active ->
            Surface(color = Mint, shape = Shape) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("前回の続きが待っています", fontWeight = FontWeight.Bold, fontSize = 18.sp)
                    Text("${QuizCategory.fromKey(active.session.category).title} · ${active.answers.size} / ${active.session.questionCount}問 回答済み", color = Muted)
                    PrimaryButton("続きから", enabled, Modifier.testTag("resume")) { onOpen(active.session.id) }
                }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SectionTitle("分野を選んで演習", "ITパスポートの知識を身につけよう")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(5, 10).forEach { n ->
                    FilterChip(selected = count == n, onClick = { count = n }, label = { Text("$n 問ずつ") }, enabled = state.active == null && enabled)
                }
            }
            if (state.active != null) Text("新しい演習は、現在の演習が終わると始められます。", color = Muted, style = MaterialTheme.typography.bodySmall)
            QuizCategory.entries.forEach { category ->
                Surface(
                    onClick = { onStart(category, count) }, enabled = enabled && state.active == null,
                    modifier = Modifier.fillMaxWidth().alpha(if (state.active == null) 1f else 0.5f).testTag("start_${category.key}"),
                    shape = RoundedCornerShape(18.dp), color = Color.White, border = BorderStroke(1.dp, Color(0xFFE1E5DD)),
                ) {
                    Row(Modifier.padding(18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        Text(category.mark, color = Forest, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.background(Mint, RoundedCornerShape(12.dp)).padding(12.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(category.title, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                            Text(category.subtitle, style = MaterialTheme.typography.bodySmall, color = Muted)
                        }
                        Text("›", color = Forest, fontSize = 28.sp)
                    }
                }
            }
        }
        if (state.history.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("これまでの記録", "タップして回答と解説を振り返る")
                state.history.forEach { result ->
                    Surface(onClick = { onOpen(result.session.id) }, enabled = enabled, shape = RoundedCornerShape(16.dp), color = Color.White) {
                        Row(Modifier.fillMaxWidth().padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(QuizCategory.fromKey(result.session.category).title, fontWeight = FontWeight.Bold)
                                Text(formatDate(result.session.completedAt!!), color = Muted, style = MaterialTheme.typography.bodySmall)
                            }
                            Text("${result.correctCount} / ${result.session.questionCount} 正解", color = Forest, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
        Text("学習記録はこの端末に自動保存されます。\n機種変更・再インストール時の引き継ぎには、まだ対応していません。", color = Muted, fontSize = 12.sp, lineHeight = 19.sp)
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun QuizScreen(record: SessionRecord, enabled: Boolean, onAnswer: (Int) -> Unit, onNext: () -> Unit) {
    val session = record.session
    val question = record.orderedQuestions[session.currentOrdinal]
    val answer = record.answers.firstOrNull { it.ordinal == session.currentOrdinal }
    val choices = remember(question.choicesJson) { decodeChoices(question.choicesJson) }
    val scroll = rememberScrollState()
    val explanationPosition = remember { BringIntoViewRequester() }
    LaunchedEffect(session.id, session.currentOrdinal, answer?.selectedIndex) {
        if (answer == null) scroll.scrollTo(0)
        else {
            withFrameNanos { }
            explanationPosition.bringIntoView()
        }
    }
    Column(
        Modifier.widthIn(max = 680.dp).fillMaxWidth().verticalScroll(scroll).padding(20.dp).testTag("quiz"),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Badge(QuizCategory.fromKey(session.category).title)
            Text("${session.currentOrdinal + 1} / ${session.questionCount} 問", fontWeight = FontWeight.Bold, color = Forest, modifier = Modifier.testTag("question_number"))
        }
        LinearProgressIndicator(progress = { record.answers.size.toFloat() / session.questionCount }, modifier = Modifier.fillMaxWidth().height(6.dp), trackColor = Color(0xFFE2E7DE))
        Surface(shape = Shape, color = Color.White) {
            Column(Modifier.fillMaxWidth().padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text("QUESTION ${session.currentOrdinal + 1}", color = Muted, letterSpacing = 2.sp, style = MaterialTheme.typography.labelMedium)
                Text(question.prompt, fontSize = 21.sp, lineHeight = 33.sp, fontWeight = FontWeight.Bold, modifier = Modifier.testTag("question_prompt"))
            }
        }
        Text(if (answer == null) "答えを1つ選んでください" else "回答を保存しました", color = Muted, style = MaterialTheme.typography.bodySmall)
        choices.forEachIndexed { index, choice ->
            val correct = answer != null && question.correctIndex == index
            val wrong = answer?.selectedIndex == index && !answer.isCorrect
            val border = if (correct) Forest else if (wrong) Clay else Color(0xFFDFE5DB)
            Surface(
                onClick = { onAnswer(index) }, enabled = enabled && answer == null,
                modifier = Modifier.fillMaxWidth().testTag("choice_$index"),
                color = if (correct) Mint else if (wrong) Color(0xFFF9EDE8) else Color.White,
                shape = RoundedCornerShape(18.dp), border = BorderStroke(if (correct || wrong) 2.dp else 1.dp, border),
            ) {
                Row(Modifier.padding(18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text(('A' + index).toString(), modifier = Modifier.background(Paper, CircleShape).padding(horizontal = 12.dp, vertical = 8.dp), color = Ink, fontWeight = FontWeight.Bold)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(choice, fontSize = 16.sp, lineHeight = 25.sp, color = Ink)
                        if (correct || wrong) Text(if (correct) "正解" else "あなたの回答", color = border, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
        if (answer != null) {
            Surface(shape = Shape, color = Mint, modifier = Modifier.bringIntoViewRequester(explanationPosition).testTag("explanation")) {
                Column(Modifier.fillMaxWidth().padding(22.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(if (answer.isCorrect) "正解！ その調子です。" else "もう一歩！ 解説で確かめよう。", fontWeight = FontWeight.Bold, color = Forest, fontSize = 18.sp)
                    Text("解説", fontWeight = FontWeight.Bold, color = Muted, style = MaterialTheme.typography.labelMedium)
                    Text(question.explanation.trim(), lineHeight = 26.sp, fontSize = 15.sp)
                }
            }
            PrimaryButton(if (session.currentOrdinal == session.questionCount - 1) "結果を見る" else "次の問題へ", enabled, Modifier.testTag("next"), onNext)
        } else {
            Text("自分のペースで考えてみましょう。\n回答すると、正解と解説を確認できます。", color = Muted, style = MaterialTheme.typography.bodySmall, lineHeight = 20.sp)
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun ResultScreen(record: SessionRecord, enabled: Boolean, onHome: () -> Unit) {
    Column(
        Modifier.widthIn(max = 680.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp).testTag("result"),
        verticalArrangement = Arrangement.spacedBy(22.dp), horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Badge("演習完了 · この端末に保存済み")
        Text("おつかれさまでした！", fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text("${QuizCategory.fromKey(record.session.category).title} · ${record.session.questionCount}問の演習", color = Muted)
        Box(Modifier.size(180.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(progress = { record.accuracy / 100f }, modifier = Modifier.fillMaxSize(), strokeWidth = 10.dp, trackColor = Mint)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("${record.correctCount} / ${record.session.questionCount}", fontSize = 38.sp, fontWeight = FontWeight.Bold, color = Forest, modifier = Modifier.testTag("score"))
                Text("正解率 ${record.accuracy}%", color = Muted)
            }
        }
        Text(if (record.accuracy == 100) "全問正解！ 知識がしっかり育っています。" else "振り返りも、次の一歩につながります。", color = Forest)
        PrimaryButton("ホームに戻る", enabled, Modifier.testTag("result_home"), onHome)
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionTitle("回答を振り返る", "問題をタップすると解説が開きます")
            record.orderedQuestions.forEach { question ->
                val answer = record.answers.first { it.ordinal == question.ordinal }
                var expanded by rememberSaveable(record.session.id, question.ordinal) { mutableStateOf(false) }
                Surface(onClick = { expanded = !expanded }, shape = RoundedCornerShape(18.dp), color = Color.White) {
                    Column(Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text("問${question.ordinal + 1}   ${if (answer.isCorrect) "正解" else "不正解"}   ${if (expanded) "−" else "+"}", color = if (answer.isCorrect) Forest else Clay, fontWeight = FontWeight.Bold)
                        Text(question.prompt, lineHeight = 25.sp)
                        if (expanded) {
                            val choices = decodeChoices(question.choicesJson)
                            HorizontalDivider(color = Mint)
                            Text("あなたの回答：${choices[answer.selectedIndex]}", color = Muted, style = MaterialTheme.typography.bodyMedium)
                            Text("正解：${choices[question.correctIndex]}", color = Forest, fontWeight = FontWeight.Bold)
                            Text(question.explanation.trim(), fontSize = 14.sp, lineHeight = 24.sp)
                        }
                    }
                }
            }
        }
        Text(formatDate(record.session.completedAt!!), color = Muted, style = MaterialTheme.typography.bodySmall)
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun PrimaryButton(label: String, enabled: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Button(onClick = onClick, enabled = enabled, modifier = modifier.fillMaxWidth().heightIn(min = 54.dp), shape = RoundedCornerShape(16.dp), contentPadding = PaddingValues(16.dp)) {
        Text(label, fontSize = 16.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun Badge(label: String) {
    Text(label, modifier = Modifier.background(Mint, RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 7.dp), color = Forest, style = MaterialTheme.typography.labelSmall)
}

@Composable
private fun Stat(label: String, value: String, modifier: Modifier) {
    Surface(modifier = modifier, color = Color.White, shape = RoundedCornerShape(16.dp)) {
        Column(Modifier.padding(horizontal = 10.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(value, color = Forest, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text(label, color = Muted, fontSize = 10.sp)
        }
    }
}

@Composable
private fun SectionTitle(title: String, subtitle: String) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Text(subtitle, color = Muted, style = MaterialTheme.typography.bodySmall)
    }
}

private fun formatDate(millis: Long): String = DateTimeFormatter.ofPattern("yyyy年M月d日 HH:mm")
    .withZone(ZoneId.systemDefault()).format(Instant.ofEpochMilli(millis))
