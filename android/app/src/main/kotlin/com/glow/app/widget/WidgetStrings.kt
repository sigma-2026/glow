package com.glow.app.widget

import android.content.Context
import java.util.Locale

/**
 * 小组件文案。
 *
 * **为什么这里手写一份而不是读 Flutter 的 ARB**：ARB 在构建时被编译进
 * Dart 代码，原生侧读不到。小组件只用到 9 条短文案，全部**逐条对齐**
 * `lib/l10n/app_<lang>.arb` 里的既有译文：
 *   moduleWeight / moduleMeal / moduleExercise / moduleSleep / moduleWater
 *   commonNotRecorded / commonAchieved / commonNotAchieved
 *   plantProgressDays / plantChooseTitle
 *
 * 桌面与 App 内必须是同一套用词 —— 用户在桌面看到「饮食」，
 * 进 App 却看到「餐食」，会以为这是两个东西。
 *
 * 修改任何一种语言的模块名时，这里要同步改（CI 无法自动校验）。
 */
data class WidgetStrings(
    val weight: String,
    val meal: String,
    val exercise: String,
    val sleep: String,
    val water: String,
    val notRecorded: String,
    val achieved: String,
    val notAchieved: String,
    /**
     * 形如「第 12 / 30 天」的模板，用 printf 占位符 `%1\$d` / `%2\$d`。
     *
     * 用字符串而不是 `(Int,Int)->String`：RemoteViews 要跨进程序列化，
     * lambda 过不了 Binder，最终会被原样打印成 `$d/$t`。
     * 调用处统一 `String.format(dayProgress, grown, target)`。
     */
    val dayProgress: String,
    /** 还没选植物时的一行提示 */
    val noPlant: String,
    val basil: String,
    val mint: String,
    val rosemary: String
) {
    companion object {
        /**
         * 按 App 内选择的语言取文案（user_preferences.app_locale）；
         * 用户没选过就跟随系统，系统语言不在 17 种内则回落英文。
         */
        fun forContext(context: Context, appLocale: String?): WidgetStrings {
            val code = appLocale?.takeIf { it.isNotBlank() }
                ?: Locale.getDefault().toLanguageTag()
            return forLanguage(code)
        }

        fun forLanguage(code: String): WidgetStrings {
            // App 把繁体中文存成独立 locale（zh_Hant / zh-Hant-TW / zh-TW / zh-HK / zh-MO）
            val norm = code.trim().replace('_', '-').lowercase(Locale.ROOT)
            val key = when {
                norm.startsWith("zh-hant") ||
                    norm.startsWith("zh-tw") ||
                    norm.startsWith("zh-hk") ||
                    norm.startsWith("zh-mo") -> "zh_Hant"
                norm.startsWith("zh") -> "zh"
                else -> norm.substringBefore('-')
            }
            return table[key] ?: table["en"]!!
        }

        private val table: Map<String, WidgetStrings> = mapOf(
            "en" to WidgetStrings(
                weight = "Weight", meal = "Meals", exercise = "Exercise",
                sleep = "Sleep", water = "Water",
                notRecorded = "Not recorded",
                achieved = "On track", notAchieved = "Off track",
                dayProgress = "Day %1\$d of %2\$d",
                noPlant = "Choose a windowsill herb",
                basil = "Basil", mint = "Mint", rosemary = "Rosemary"
            ),
            "zh" to WidgetStrings(
                weight = "体重", meal = "饮食", exercise = "运动",
                sleep = "睡眠", water = "饮水",
                notRecorded = "未记录",
                achieved = "已达标", notAchieved = "未达标",
                dayProgress = "第 %1\$d / %2\$d 天",
                noPlant = "选一株窗台香草",
                basil = "罗勒", mint = "薄荷", rosemary = "迷迭香"
            ),
            "zh_Hant" to WidgetStrings(
                weight = "體重", meal = "飲食", exercise = "運動",
                sleep = "睡眠", water = "飲水",
                notRecorded = "未記錄",
                achieved = "已達標", notAchieved = "未達標",
                dayProgress = "第 %1\$d / %2\$d 天",
                noPlant = "選一株窗台香草",
                basil = "羅勒", mint = "薄荷", rosemary = "迷迭香"
            ),
            "ja" to WidgetStrings(
                weight = "体重", meal = "食事", exercise = "運動",
                sleep = "睡眠", water = "水分",
                notRecorded = "未記録",
                achieved = "達成", notAchieved = "未達成",
                dayProgress = "%2\$d 日中 %1\$d 日目",
                noPlant = "窓辺のハーブを選ぶ",
                basil = "バジル", mint = "ミント", rosemary = "ローズマリー"
            ),
            "ko" to WidgetStrings(
                weight = "체중", meal = "식사", exercise = "운동",
                sleep = "수면", water = "수분",
                notRecorded = "기록 없음",
                achieved = "달성", notAchieved = "미달성",
                dayProgress = "%2\$d일 중 %1\$d일째",
                noPlant = "창가 허브를 골라 보세요",
                basil = "바질", mint = "민트", rosemary = "로즈메리"
            ),
            "es" to WidgetStrings(
                weight = "Peso", meal = "Comidas", exercise = "Ejercicio",
                sleep = "Sueño", water = "Agua",
                notRecorded = "Sin registro",
                achieved = "En meta", notAchieved = "Fuera de meta",
                dayProgress = "Día %1\$d de %2\$d",
                noPlant = "Elige una hierba de ventana",
                basil = "Albahaca", mint = "Menta", rosemary = "Romero"
            ),
            "pt" to WidgetStrings(
                weight = "Peso", meal = "Refeições", exercise = "Exercício",
                sleep = "Sono", water = "Água",
                notRecorded = "Sem registro",
                achieved = "Na meta", notAchieved = "Fora da meta",
                dayProgress = "Dia %1\$d de %2\$d",
                noPlant = "Escolha uma erva de janela",
                basil = "Manjericão", mint = "Hortelã", rosemary = "Alecrim"
            ),
            "fr" to WidgetStrings(
                weight = "Poids", meal = "Repas", exercise = "Sport",
                sleep = "Sommeil", water = "Eau",
                notRecorded = "Non renseigné",
                achieved = "Objectif atteint", notAchieved = "Objectif manqué",
                dayProgress = "Jour %1\$d sur %2\$d",
                noPlant = "Choisissez un aromate de rebord",
                basil = "Basilic", mint = "Menthe", rosemary = "Romarin"
            ),
            "de" to WidgetStrings(
                weight = "Gewicht", meal = "Essen", exercise = "Sport",
                sleep = "Schlaf", water = "Wasser",
                notRecorded = "Nicht erfasst",
                achieved = "Ziel erreicht", notAchieved = "Ziel verfehlt",
                dayProgress = "Tag %1\$d von %2\$d",
                noPlant = "Wähle ein Fensterbank-Kraut",
                basil = "Basilikum", mint = "Minze", rosemary = "Rosmarin"
            ),
            "it" to WidgetStrings(
                weight = "Peso", meal = "Pasti", exercise = "Esercizio",
                sleep = "Sonno", water = "Acqua",
                notRecorded = "Non registrato",
                achieved = "Obiettivo raggiunto", notAchieved = "Obiettivo mancato",
                dayProgress = "Giorno %1\$d di %2\$d",
                noPlant = "Scegli un'erba da davanzale",
                basil = "Basilico", mint = "Menta", rosemary = "Rosmarino"
            ),
            "ru" to WidgetStrings(
                weight = "Вес", meal = "Питание", exercise = "Спорт",
                sleep = "Сон", water = "Вода",
                notRecorded = "Нет записи",
                achieved = "Цель достигнута", notAchieved = "Цель не достигнута",
                dayProgress = "День %1\$d из %2\$d",
                noPlant = "Выберите траву для подоконника",
                basil = "Базилик", mint = "Мята", rosemary = "Розмарин"
            ),
            "ar" to WidgetStrings(
                weight = "الوزن", meal = "الطعام", exercise = "الرياضة",
                sleep = "النوم", water = "الماء",
                notRecorded = "غير مسجّل",
                achieved = "ضمن الهدف", notAchieved = "خارج الهدف",
                dayProgress = "اليوم %1\$d من %2\$d",
                noPlant = "اختر عشبة لِنافذتك",
                basil = "ريحان", mint = "نعناع", rosemary = "إكليل الجبل"
            ),
            "hi" to WidgetStrings(
                weight = "वज़न", meal = "खाना", exercise = "व्यायाम",
                sleep = "नींद", water = "पानी",
                notRecorded = "दर्ज नहीं",
                achieved = "लक्ष्य पूरा", notAchieved = "लक्ष्य अधूरा",
                dayProgress = "%2\$d में से दिन %1\$d",
                noPlant = "खिड़की के लिए एक जड़ी-बूटी चुनें",
                basil = "तुलसी", mint = "पुदीना", rosemary = "रोज़मेरी"
            ),
            "id" to WidgetStrings(
                weight = "Berat badan", meal = "Makanan", exercise = "Olahraga",
                sleep = "Tidur", water = "Air",
                notRecorded = "Belum dicatat",
                achieved = "Tercapai", notAchieved = "Belum tercapai",
                dayProgress = "Hari %1\$d dari %2\$d",
                noPlant = "Pilih herbal untuk ambang jendela",
                basil = "Kemangi", mint = "Mint", rosemary = "Rosemary"
            ),
            "tr" to WidgetStrings(
                weight = "Kilo", meal = "Yemek", exercise = "Egzersiz",
                sleep = "Uyku", water = "Su",
                notRecorded = "Kayıt yok",
                achieved = "Hedef tutuldu", notAchieved = "Hedef tutulmadı",
                dayProgress = "%2\$d günün %1\$d. günü",
                noPlant = "Pencere için bir bitki seç",
                basil = "Fesleğen", mint = "Nane", rosemary = "Biberiye"
            ),
            "vi" to WidgetStrings(
                weight = "Cân nặng", meal = "Bữa ăn", exercise = "Vận động",
                sleep = "Giấc ngủ", water = "Nước",
                notRecorded = "Chưa ghi",
                achieved = "Đạt mục tiêu", notAchieved = "Chưa đạt",
                dayProgress = "Ngày %1\$d / %2\$d",
                noPlant = "Chọn một loại rau thơm cho bệ cửa",
                basil = "Húng quế", mint = "Bạc hà", rosemary = "Hương thảo"
            ),
            "th" to WidgetStrings(
                weight = "น้ำหนัก", meal = "อาหาร", exercise = "ออกกำลังกาย",
                sleep = "การนอน", water = "น้ำ",
                notRecorded = "ยังไม่บันทึก",
                achieved = "ถึงเป้าหมาย", notAchieved = "ไม่ถึงเป้าหมาย",
                dayProgress = "วันที่ %1\$d จาก %2\$d",
                noPlant = "เลือกสมุนไพรริมหน้าต่าง",
                basil = "โหระพา", mint = "สะระแหน่", rosemary = "โรสแมรี"
            ),
        )
    }
}
