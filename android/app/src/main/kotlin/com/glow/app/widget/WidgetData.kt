package com.glow.app.widget

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.graphics.Color
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import org.json.JSONObject

/**
 * 桌面小组件的数据来源。
 *
 * 直接读 Flutter(sqflite) 写的同一个 `glow_health.db`。
 *
 * **为什么不走「Flutter 写快照」**：小组件必须在本 App 从未启动、
 * 或设备刚重启之后也能显示正确数据。快照方案在那些时刻是空的，
 * 用户看到的是一个空白小组件 —— 那还不如不装。
 *
 * **口径必须与 Dart 侧一致**（改动前请对照）：
 * - 今日体重：`weight_records` 里 date = 今天
 * - 睡眠达标：`is_early_sleep == 1`；饮水达标：`is_enough_water == 1`
 * - 饮食 / 运动：当天是否有记录
 * - 植物：`user_preferences.garden_state` 的 planted，累计天数按
 *   「roundStart 之后有记录的自然日数」算，并取 highWater 与实时值
 *   的较大者 —— 删记录不会让植物缩回去（app 的硬约束）。
 *
 * 读失败一律回落到「空数据」，绝不抛异常：小组件崩溃会连累桌面。
 */
object WidgetData {

    private const val DB_NAME = "glow_health.db"
    private const val TAG = "GlowWidget"

    /** 一轮植物长成需要的天数，与 Dart 侧 `kPlantRoundTarget` 一致。 */
    const val PLANT_TARGET_DAYS = 30

    /** 阶段阈值，与 Dart 侧 `kPlantStageThresholds` 一致。 */
    private val PLANT_STAGE_THRESHOLDS = intArrayOf(0, 3, 10, 19, 30)

    data class ModuleState(
        val done: Boolean,
        val recorded: Boolean,
        val count: Int,
        val value: Double?
    )

    data class PlantState(
        val species: String,
        val stage: Int,
        val grown: Int,
        val target: Int,
        val mature: Boolean
    )

    data class Snapshot(
        val weight: Double?,
        val weightAt: String?,
        val done: Int,
        val total: Int,
        val modules: Map<String, ModuleState>,
        val plant: PlantState?,
        /** App 里用户选的语言（en / zh / ja …）；null = 跟随系统 */
        val locale: String?,
        /** 体重显示单位（"kg" | "lb"） */
        val weightUnit: String = "kg"
    ) {
        companion object {
            val EMPTY = Snapshot(
                weight = null,
                weightAt = null,
                done = 0,
                total = 5,
                modules = emptyMap(),
                plant = null,
                locale = null,
                weightUnit = "kg"
            )
        }
    }

    /** 读取一次快照。任何异常都回落到 EMPTY。 */
    fun load(context: Context): Snapshot {
        var db: SQLiteDatabase? = null
        return try {
            val file = dbFile(context) ?: return Snapshot.EMPTY
            if (!file.exists()) return Snapshot.EMPTY
            // 用只读打开，且不允许创建：小组件绝不能写用户的库。
            db = SQLiteDatabase.openDatabase(
                file.absolutePath, null, SQLiteDatabase.OPEN_READONLY
            )
            readFrom(db)
        } catch (t: Throwable) {
            Snapshot.EMPTY
        } finally {
            try { db?.close() } catch (_: Throwable) {}
        }
    }

    /**
     * sqflite 在 Android 上把库放在 `databases/` 子目录。
     *
     * 不用 `context.getDatabasePath()`：它返回的是 Android 原生 SQLite
     * 的约定路径，Flutter 插件的布局与它一致，但如果将来 Flutter 改了
     * 目录，这里也要能兜住，所以两条路都试。
     */
    private fun dbFile(context: Context): File? {
        val primary = File(context.applicationInfo.dataDir, "databases/$DB_NAME")
        if (primary.exists()) return primary
        return try {
            context.getDatabasePath(DB_NAME)
        } catch (_: Throwable) {
            null
        }
    }

    private fun readFrom(db: SQLiteDatabase): Snapshot {
        val today = todayString()

        // ---------- 今日体重 ----------
        var weight: Double? = null
        var weightAt: String? = null
        query(db, "SELECT weight, created_at FROM weight_records WHERE date = ? LIMIT 1", arrayOf(today)) { c ->
            weight = c.getDouble(0)
            weightAt = c.getStringOrNull(1)
        }

        // ---------- 睡眠 / 饮水 ----------
        var sleepRecorded = false
        var sleepDone = false
        query(db, "SELECT is_early_sleep FROM sleep_records WHERE date = ? LIMIT 1", arrayOf(today)) { c ->
            sleepRecorded = true
            sleepDone = c.getInt(0) == 1
        }
        var waterRecorded = false
        var waterDone = false
        query(db, "SELECT is_enough_water FROM water_records WHERE date = ? LIMIT 1", arrayOf(today)) { c ->
            waterRecorded = true
            waterDone = c.getInt(0) == 1
        }

        // ---------- 饮食 / 运动（一天可能多笔） ----------
        val mealCount = count(db, "SELECT COUNT(*) FROM meal_records WHERE date = ?", arrayOf(today))
        val exerciseCount = count(db, "SELECT COUNT(*) FROM exercise_records WHERE date = ?", arrayOf(today))

        val modules = mapOf(
            "weight" to ModuleState(weight != null, weight != null, if (weight != null) 1 else 0, weight),
            "meal" to ModuleState(mealCount > 0, mealCount > 0, mealCount, null),
            "exercise" to ModuleState(exerciseCount > 0, exerciseCount > 0, exerciseCount, null),
            "sleep" to ModuleState(sleepDone, sleepRecorded, if (sleepRecorded) 1 else 0, null),
            "water" to ModuleState(waterDone, waterRecorded, if (waterRecorded) 1 else 0, null)
        )
        // 完成度口径与首页一致：记了「否」不算完成
        val done = modules.values.count { it.done }

        // ---------- 语言与单位 ----------
        val locale = readPref(db, "app_locale")
        val weightUnit = readPref(db, "weight_unit")?.takeIf { it == "lb" } ?: "kg"

        // ---------- 植物 ----------
        val plant = readPlant(db, today)

        return Snapshot(
            weight = weight,
            weightAt = weightAt,
            done = done,
            total = 5,
            modules = modules,
            plant = plant,
            locale = locale,
            weightUnit = weightUnit
        )
    }

    /**
     * 植物状态。
     *
     * 累计天数 = roundStart 之后、有任意记录的自然日数；
     * 再与持久化的 highWater 取大 —— 后者只增不减，
     * 保证用户删掉某天记录时植物不会缩回去。
     */
    private fun readPlant(db: SQLiteDatabase, today: String): PlantState? {
        val raw = readPref(db, "garden_state") ?: return null
        return try {
            val root = JSONObject(raw)
            val planted = root.optJSONObject("planted") ?: return null
            val species = planted.optString("speciesId", "basil").ifEmpty { "basil" }
            val roundStart = planted.optString("roundStart", "")
            val highWater = planted.optInt("highWater", 0)

            val realDays = countRecordedDays(db, roundStart, today)
            val grown = maxOf(realDays, highWater).coerceIn(0, PLANT_TARGET_DAYS)
            val stage = stageForDays(grown)

            PlantState(
                species = species,
                stage = stage,
                grown = grown,
                target = PLANT_TARGET_DAYS,
                mature = grown >= PLANT_TARGET_DAYS
            )
        } catch (_: Throwable) {
            null
        }
    }

    /** roundStart 之后有记录的自然日数（五张表任一有记录即算）。 */
    private fun countRecordedDays(db: SQLiteDatabase, roundStart: String, today: String): Int {
        if (roundStart.isEmpty()) return 0
        val sql = """
            SELECT COUNT(*) FROM (
                SELECT date FROM weight_records WHERE date >= ? AND date <= ?
                UNION
                SELECT date FROM meal_records WHERE date >= ? AND date <= ?
                UNION
                SELECT date FROM exercise_records WHERE date >= ? AND date <= ?
                UNION
                SELECT date FROM sleep_records WHERE date >= ? AND date <= ?
                UNION
                SELECT date FROM water_records WHERE date >= ? AND date <= ?
            )
        """.trimIndent()
        val args = Array(10) { if (it % 2 == 0) roundStart else today }
        return count(db, sql, args)
    }

    private fun stageForDays(days: Int): Int {
        var stage = 0
        for (i in PLANT_STAGE_THRESHOLDS.indices) {
            if (days >= PLANT_STAGE_THRESHOLDS[i]) stage = i
        }
        return stage
    }

    // ---------- 小工具 ----------

    fun todayString(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)

    private fun readPref(db: SQLiteDatabase, key: String): String? {
        var out: String? = null
        query(db, "SELECT value FROM user_preferences WHERE key = ? LIMIT 1", arrayOf(key)) { c ->
            out = c.getStringOrNull(0)
        }
        return out
    }

    private inline fun query(
        db: SQLiteDatabase,
        sql: String,
        args: Array<String>,
        block: (android.database.Cursor) -> Unit
    ) {
        try {
            db.rawQuery(sql, args).use { c -> if (c.moveToFirst()) block(c) }
        } catch (_: Throwable) {
            // 表不存在 / 结构差异：当作没有数据
        }
    }

    private fun count(db: SQLiteDatabase, sql: String, args: Array<String>): Int {
        var n = 0
        query(db, sql, args) { c -> n = c.getInt(0) }
        return n
    }

    private fun android.database.Cursor.getStringOrNull(index: Int): String? =
        if (isNull(index)) null else getString(index)

    /** 把 #RRGGBB 解析成 Color；失败返回 fallback。 */
    fun parseColor(hex: String, fallback: Int): Int = try {
        Color.parseColor(hex)
    } catch (_: Throwable) {
        fallback
    }
}
