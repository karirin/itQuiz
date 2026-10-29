package jp.itquiz.android.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

enum class QuizCategory(val key: String, val title: String, val subtitle: String, val mark: String) {
    BASIC("basic", "基礎", "ITの基本を、一歩ずつ。", "01"),
    TECHNOLOGY("technology", "テクノロジ", "仕組みを知ると、世界が広がる。", "02"),
    STRATEGY("strategy", "ストラテジ", "ビジネスとITをつなぐ。", "03"),
    MANAGEMENT("management", "マネジメント", "計画から運用までを学ぶ。", "04");

    companion object {
        fun fromKey(key: String) = entries.first { it.key == key }
    }
}

fun decodeChoices(json: String): List<String> {
    val array = JSONArray(json)
    return List(array.length()) { array.getString(it) }
}

data class QuestionCatalog(val version: String, val questions: List<QuestionEntity>) {
    companion object {
        fun read(context: Context): QuestionCatalog {
            val root = JSONObject(context.assets.open("questions.json").bufferedReader().use { it.readText() })
            require(root.getInt("schemaVersion") == 1) { "Unsupported question schema" }
            val version = root.getString("contentVersion")
            val raw = root.getJSONArray("questions")
            val questions = List(raw.length()) { index ->
                val q = raw.getJSONObject(index)
                val category = q.getString("category")
                QuizCategory.fromKey(category)
                val choices = q.getJSONArray("choices")
                val correct = q.getInt("correctAnswerIndex")
                require(choices.length() == 4 && correct in 0..3)
                val ordinal = q.getInt("sourceOrdinal")
                QuestionEntity(
                    "$category:$ordinal", q.getString("id"), category, ordinal,
                    q.getString("question"), choices.toString(), correct, q.getString("explanation"), version,
                )
            }
            require(questions.isNotEmpty())
            require(questions.map { it.catalogKey }.distinct().size == questions.size)
            return QuestionCatalog(version, questions)
        }
    }
}
