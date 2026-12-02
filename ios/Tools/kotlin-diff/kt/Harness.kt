// Differential harness, Kotlin side: enumerates the public API of core/domain by reflection, calls
// every member over grids of inputs, and writes (a) api.jsonl, the API description the Swift side is
// generated from, (b) calls.tsv, the exact calls made, (c) kotlin.txt, one canonical result per call.
import com.example.kept.core.domain.*
import java.io.File
import java.io.PrintWriter
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.util.Random
import kotlin.reflect.KClass
import kotlin.reflect.KFunction
import kotlin.reflect.KParameter
import kotlin.reflect.KType
import kotlin.reflect.KVisibility
import kotlin.reflect.full.companionObject
import kotlin.reflect.full.companionObjectInstance
import kotlin.reflect.full.declaredMemberFunctions
import kotlin.reflect.full.declaredMemberProperties
import kotlin.reflect.full.memberProperties
import kotlin.reflect.full.primaryConstructor
import kotlin.reflect.full.superclasses
import kotlin.reflect.full.valueParameters
import kotlin.reflect.jvm.isAccessible
import kotlin.reflect.jvm.javaField

const val PKG = "com.example.kept.core.domain"
val EXCLUDED = setOf("AccountCopy", "SignInUi", "SettingsRowFit")
/** Not exercised with random arguments (see the manual scenarios). */
val SKIP_AUTO = setOf("PetalShower.of", "PetalShower.init", "PetalShower.Petal.init")
const val US = '\u001F'
const val RS = '\u001E'

val ZONES = listOf("Europe/London", "America/Los_Angeles", "Asia/Kolkata", "UTC", "Pacific/Auckland", "America/St_Johns", "Australia/Lord_Howe")

// ---------------------------------------------------------------------------------------------
// Canonical text

fun camel(n: String): String {
    val parts = n.lowercase().split('_')
    return parts[0] + parts.drop(1).joinToString("") { it.replaceFirstChar(Char::uppercase) }
}

fun quote(s: String): String {
    val sb = StringBuilder("\"")
    var i = 0
    while (i < s.length) {
        val cp = s.codePointAt(i); i += Character.charCount(cp)
        when {
            cp == '"'.code -> sb.append("\\\"")
            cp == '\\'.code -> sb.append("\\\\")
            cp in 0x20..0x7E -> sb.appendCodePoint(cp)
            else -> sb.append("\\u{").append(Integer.toHexString(cp).uppercase()).append("}")
        }
    }
    return sb.append('"').toString()
}

fun unquote(t: String): String {
    require(t.length >= 2 && t.first() == '"' && t.last() == '"') { "not quoted: $t" }
    val sb = StringBuilder()
    var i = 1
    while (i < t.length - 1) {
        val c = t[i]
        if (c == '\\') {
            val n = t[i + 1]
            if (n == 'u') {
                val end = t.indexOf('}', i)
                sb.appendCodePoint(t.substring(i + 3, end).toInt(16)); i = end + 1
            } else { sb.append(n); i += 2 }
        } else { sb.append(c); i++ }
    }
    return sb.toString()
}

fun canon(x: Any?): String = when (x) {
    null -> "nil"
    is Boolean -> x.toString()
    is Int -> x.toString()
    is Long -> x.toString()
    is Float -> "~" + x.toDouble().toString()
    is Double -> "~$x"
    is String -> quote(x)
    is Char -> quote(x.toString())
    is Enum<*> -> camel(x.name)
    is LocalDate -> "D$x"
    is Instant -> "I${x.toEpochMilli()}"
    is Duration -> x.toMillis().toString()
    is Pair<*, *> -> "(${canon(x.first)}, ${canon(x.second)})"
    is Set<*> -> "{" + x.map { canon(it) }.sorted().joinToString(", ") + "}"
    is Map<*, *> -> "{" + x.entries.map { canon(it.key) + ": " + canon(it.value) }.sorted().joinToString(", ") + "}"
    is Collection<*> -> "[" + x.joinToString(", ") { canon(it) } + "]"
    is LongArray -> "[" + x.joinToString(", ") + "]"
    else -> obj(x)
}

fun obj(x: Any): String {
    val k = x::class
    val ctor = k.primaryConstructor ?: error("no constructor for $k")
    val props = k.memberProperties.associateBy { it.name }
    return k.simpleName + "(" + ctor.parameters.joinToString(", ") { p ->
        val prop = props[p.name] ?: error("no property ${p.name} on $k")
        prop.isAccessible = true
        p.name + "=" + canon(prop.getter.call(x))
    } + ")"
}

// ---------------------------------------------------------------------------------------------
// The API model

data class P(val name: String, val kind: String, val optional: Boolean)

class Fn(
    val id: String, val owner: String, val name: String,
    /** const | static | ctor | iprop | ifun | top */
    val form: String,
    val recv: String?,
    val params: List<P>,
    val ret: String,
    val call: (List<Any?>) -> Any?,
    val callDefaults: ((List<Any?>) -> Any?)? = null,
)

val enumClasses = mutableMapOf<String, Class<*>>("DayOfWeek" to DayOfWeek::class.java)
val sampleTypes = linkedSetOf<String>()
val manual = mutableListOf<String>()

fun ownerName(c: Class<*>): String = c.name.removePrefix("$PKG.").replace('$', '.')
fun isSealedSubclass(k: KClass<*>) = k.superclasses.any { it.isSealed }

fun kindOf(t: KType): String? {
    val c = t.classifier as? KClass<*> ?: return null
    val base: String? = when {
        c == Int::class -> "int"
        c == Long::class -> "long"
        c == Boolean::class -> "bool"
        c == Float::class -> "float"
        c == String::class -> "str"
        c == LocalDate::class -> "date"
        c == Instant::class -> "instant"
        c == ZoneId::class -> "zone"
        c == LocalTime::class -> "time"
        c == LocalDateTime::class -> "datetime"
        c == DayOfWeek::class -> "enum:DayOfWeek"
        c.java.isEnum && c.java.name.startsWith(PKG) -> "enum:${ownerName(c.java)}"
        c == List::class || c == Collection::class || c == Iterable::class -> t.arguments[0].type?.let { kindOf(it) }?.let { "list:$it" }
        c == Set::class -> t.arguments[0].type?.let { kindOf(it) }?.let { "set:$it" }
        c == Map::class -> {
            val k = t.arguments[0].type?.let { kindOf(it) }; val v = t.arguments[1].type?.let { kindOf(it) }
            if (k == null || v == null) null else "map:$k|$v"
        }
        c == PetalShower::class -> "sample:PetalShower"
        c.isData && c.java.name.startsWith(PKG) && !isSealedSubclass(c) -> "sample:${ownerName(c.java)}"
        else -> null
    }
    return base?.let { if (t.isMarkedNullable) "opt:$it" else it }
}

fun retKind(t: KType): String = if (t.classifier == Duration::class) "duration" else kindOf(t) ?: "other"

fun discover(classesDir: File): List<Fn> {
    val names = File(classesDir, PKG.replace('.', '/')).list()!!.filter { it.endsWith(".class") }.map { it.removeSuffix(".class") }.sorted()
    val classes = names.filter { n ->
        !n.endsWith("Kt") && !Regex("""\$\d""").containsMatchIn(n) && !n.contains("\$\$") &&
            !n.endsWith("\$WhenMappings") && !n.endsWith("\$EntriesMappings") && !n.endsWith("\$DefaultImpls")
    }.map { Class.forName("$PKG.$it") }.filter { ownerName(it).split('.')[0] !in EXCLUDED }
    for (jc in classes) if (jc.isEnum) enumClasses[ownerName(jc)] = jc
    val fns = mutableListOf<Fn>()
    for (jc in classes) {
        val k = jc.kotlin
        if (k.isCompanion) continue
        val owner = ownerName(jc)
        val obj = k.objectInstance
        if (obj != null) { statics(fns, k, obj, owner); continue }
        k.companionObject?.let { statics(fns, it, k.companionObjectInstance!!, owner) }
        if (jc.isInterface) continue
        if (isSealedSubclass(k)) {
            val ctorNames = k.primaryConstructor?.parameters?.map { it.name }.orEmpty()
            k.declaredMemberProperties.filter { it.visibility == KVisibility.PUBLIC && it.name !in ctorNames }.forEach { manual += "$owner#${it.name} (member of a sealed subclass)" }
            continue
        }
        val recv = when {
            jc.isEnum -> "enum:$owner"
            k.isData || k == PetalShower::class -> "sample:$owner"
            else -> { manual += "$owner (class with no receiver samples)"; continue }
        }
        if (!jc.isEnum) {
            sampleTypes += owner
            val ctor = k.primaryConstructor!!
            val ps = ctor.parameters.map { P(it.name!!, kindOf(it.type) ?: "?", it.isOptional) }
            val id = "$owner.init"
            if (ps.any { it.kind == "?" }) manual += "$id (parameter of a kind the harness cannot make)"
            else fns += Fn(id, owner, "init", "ctor", null, ps, "sample:$owner",
                call = { a -> ctor.call(*a.toTypedArray()) },
                callDefaults = if (ps.any { it.optional }) { a ->
                    ctor.callBy(ctor.parameters.filter { !it.isOptional }.zip(a).toMap())
                } else null)
        }
        val ctorNames = if (jc.isEnum) emptyList() else k.primaryConstructor!!.parameters.map { it.name }
        for (p in k.declaredMemberProperties) {
            if (p.visibility != KVisibility.PUBLIC || p.name in ctorNames) continue
            fns += Fn("$owner#${p.name}", owner, p.name, "iprop", recv, emptyList(), retKind(p.returnType), call = { a -> p.getter.call(a[0]) })
        }
        for (f in k.declaredMemberFunctions) {
            if (f.visibility != KVisibility.PUBLIC) continue
            if (f.name in setOf("copy", "equals", "hashCode", "toString") || f.name.matches(Regex("component\\d+"))) continue
            addFunction(fns, f, owner, "$owner#${f.name}", "ifun", recv, null)
        }
    }
    // Top-level declarations.
    fns += Fn("top.BREAK_COUNTDOWN_SECONDS", "", "BREAK_COUNTDOWN_SECONDS", "top", null, emptyList(), "int", call = { BREAK_COUNTDOWN_SECONDS })
    fns += Fn("top.minuteOfDayLabel", "", "minuteOfDayLabel", "top", null, listOf(P("minute", "int", false)), "str", call = { a -> (a[0] as Int).minuteOfDayLabel() })
    val dup = fns.groupBy { it.id }.filter { it.value.size > 1 }.keys
    check(dup.isEmpty()) { "duplicate ids: $dup" }
    return fns
}

fun statics(fns: MutableList<Fn>, k: KClass<*>, instance: Any, owner: String) {
    for (p in k.declaredMemberProperties) {
        if (p.visibility != KVisibility.PUBLIC) continue
        fns += Fn("$owner.${p.name}", owner, p.name, "const", null, emptyList(), retKind(p.returnType), call = {
            // A `const val` is a static field with no receiver.
            if (p.isConst) p.javaField!!.also { f -> f.isAccessible = true }.get(null) else p.getter.call(instance)
        })
    }
    for (f in k.declaredMemberFunctions) {
        if (f.visibility != KVisibility.PUBLIC) continue
        addFunction(fns, f, owner, "$owner.${f.name}", "static", null, instance)
    }
}

fun addFunction(fns: MutableList<Fn>, f: KFunction<*>, owner: String, id: String, form: String, recv: String?, instance: Any?) {
    val ps = f.valueParameters.map { P(it.name!!, kindOf(it.type) ?: "?", it.isOptional) }
    if (ps.any { it.kind == "?" }) { manual += "$id(${ps.joinToString { it.name + ": " + it.kind }}) (parameter of a kind the harness cannot make)"; return }
    val instParam = f.parameters.first { it.kind == KParameter.Kind.INSTANCE }
    fns += Fn(id, owner, f.name, form, recv, ps, retKind(f.returnType),
        call = { a -> if (instance != null) f.call(instance, *a.toTypedArray()) else f.call(*a.toTypedArray()) },
        callDefaults = if (ps.any { it.optional }) { a ->
            val required = f.valueParameters.filter { !it.isOptional }
            if (instance != null) f.callBy(mapOf(instParam to instance) + required.zip(a).toMap())
            else f.callBy(mapOf(instParam to a[0]) + required.zip(a.drop(1)).toMap())
        } else null)
}

// ---------------------------------------------------------------------------------------------
// Inputs

val MINUTES = listOf(0, 1, 30, 59, 60, 90, 120, 150, 300, 359, 360, 420, 421, 615, 720, 721, 780, 1200, 1215, 1260, 1290, 1320, 1380, 1410, 1439)
val DPS = listOf(0, 96, 110, 150, 180, 232, 252, 271, 300, 312, 320, 352, 360, 375, 390, 393, 402, 412, 430, 460, 480, 592, 600, 640, 667, 760, 844, 915, 932, 1024)
val MS = listOf(-1, 0, 1, 149, 150, 499, 500, 850, 999, 1000, 1001, 1500, 1899, 1900, 1999, 2000, 2250, 2500, 2600, 3700, 59_000, 59_999, 60_000, 61_000, 120_000, 120_001, 3_600_000)
val COUNTS = listOf(-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 20, 29, 30, 59, 60, 61, 99, 100, 101, 365, 999, 1000, 5000)
val IDS = listOf(1, 2, 3, 4, 7)
val UNIT_FLOATS = listOf("-0.5", "0", "0.05", "0.1", "0.25", "0.5", "0.75", "0.8", "0.85", "0.9", "0.925", "1", "1.2")
val FONT_SCALES = listOf("0.85", "1", "1.3", "1.49", "1.5", "2")
val DP_FLOATS = DPS.map { it.toString() } + listOf("271.5", "110.25", "393.33", "58.75", "-60", "472", "206")
val UNITS_POOL = listOf("min", "pages", "times", "glasses", "photo", "check-in", "", " ", "km")
val DATE_STRS = listOf("2026-11-22", "2026-11-25", "2026-11-28", "2026-12-01")
val WEEK_KEYS = listOf("", "2026-W47", "2026-W48", "2026-W49", "2026-W53", "2027-W1")
val TIME_LABELS = listOf("9:00 pm", "7:30 am", "12:00 pm")
val STORED = listOf("", "Exercise", "Exercise\nRead", "Exercise\n\n Read \n", "a\r\nb", "\n", "Tidy room\nRead Dune\nStudy")
val PKGS = listOf("com.instagram.android", "com.spotify.music", "com.google.android.dialer", "com.android.chrome", "com.zenai.kept", "com.android.settings", "", " ", "android", "com.newly.installed")
val SHORT = listOf("Today", "30 min", "", "1 time")
val NAMES = listOf(
    "Exercise", "Tidy room", "Read Dune", "TV-free night", " yoga ", "", "   ", "walk the dog", "ßen", "İstanbul",
    "éclair", "Éclair", "😀 run", "a", "A", "AB", "aB", "x".repeat(40), "Read in my room", "20 push-ups", "Go for a RUN",
    " Swim ", "\tTab", "Drink water", "Call grandma", "Make my bed", "exercise", "READ", "Read", "Practice", "Study", "Bedtime by 10",
    "école", "ǆungla", "Sit-ups x3", "tidy  room", "Practice guitar", "Journal", "ẞig", "ırmak", "EXERCİSE", "Exercıse",
    " wide", "abcdefghijklmnopqrstuvwxyz1😀z", "ab😀",
)

// 2026-11-15 .. 2026-12-08, the year's end, DST changes in London and Los Angeles, a leap day.
val DATES: List<Long> = run {
    val out = mutableListOf<Long>()
    var d = LocalDate.of(2026, 11, 15)
    while (!d.isAfter(LocalDate.of(2026, 12, 8))) { out += d.toEpochDay(); d = d.plusDays(1) }
    for (s in listOf("2026-12-27", "2026-12-28", "2026-12-31", "2027-01-01", "2027-01-03", "2027-01-04", "2026-10-24", "2026-10-25", "2026-10-26",
        "2026-10-31", "2026-11-01", "2026-11-02", "2027-03-13", "2027-03-14", "2027-03-27", "2027-03-28", "2028-02-29", "2024-12-30", "2021-01-03")) out += LocalDate.parse(s).toEpochDay()
    out
}
val NEAR_DATES: List<Long> = DATES.take(24)
val INSTANTS: List<Long> = run {
    val base = Instant.parse("2026-11-25T12:00:00Z").toEpochMilli()
    listOf(-8 * 86_400_000L, -7 * 86_400_000L - 1000, -7 * 86_400_000L, -7 * 86_400_000L + 1, -3 * 86_400_000L, -86_400_000L, -7_200_000L, -600_000L, -1L, 0L, 1L,
        600_000L, 601_000L, 3_600_000L, 86_400_000L, 5 * 86_400_000L).map { base + it }
}

fun intGrid(name: String): List<Int> {
    val n = name.lowercase()
    return when {
        n.contains("minute") || n in setOf("from", "until", "due", "picked", "newfrom", "newuntil", "oldfrom", "olduntil", "m") -> MINUTES
        n.endsWith("dp") || n.contains("screen") || n.contains("width") || n.contains("height") -> DPS
        n.contains("ms") || n.contains("millis") || n == "now" || n == "opensince" -> MS
        n == "index" -> listOf(-1, 0, 1, 8, 12, 16, 20, 24, 25)
        n in setOf("sessions", "loggedat") -> MS
        n == "id" || n.endsWith("id") || n.endsWith("ids") || n == "order" || n in setOf("notified", "showing", "clear") -> IDS
        n == "dayofweek" -> (1..7).toList()
        else -> COUNTS
    }
}

fun strGrid(name: String): List<String> {
    val n = name.lowercase()
    return when {
        n == "unit" || n == "u" -> UNITS_POOL
        n == "today" || n.endsWith("date") -> DATE_STRS
        n == "shieldweekkey" -> WEEK_KEYS
        n == "giveup" || n == "breakuntil" -> TIME_LABELS
        n == "stored" -> STORED
        n == "pkg" || n.contains("package") || n in setOf("hardallowlist", "userexceptions", "launchable", "resolved", "hard") -> PKGS
        n in setOf("target", "goaltarget", "iconkey", "amount", "confirm", "tododetail", "todaydetail", "hint", "ask") -> SHORT
        else -> NAMES
    }
}

val samples = mutableMapOf<String, MutableList<Any>>()

/** Tokens a parameter of [kind] named [name] may take. */
fun grid(kind: String, name: String, rnd: Random): List<String> = when {
    kind.startsWith("opt:") -> listOf("nil") + grid(kind.substring(4), name, rnd)
    kind == "int" || kind == "long" -> intGrid(name).map { it.toString() }
    kind == "bool" -> listOf("false", "true")
    kind == "float" -> { val n = name.lowercase(); if (n == "fontscale") FONT_SCALES else if (n in setOf("t", "e", "fadeoutfrom")) UNIT_FLOATS else DP_FLOATS }
    kind == "str" -> strGrid(name).map { quote(it) }
    kind == "date" -> DATES.map { it.toString() }
    kind == "instant" -> INSTANTS.map { it.toString() }
    kind == "zone" -> ZONES.indices.map { it.toString() }
    kind == "time" -> listOf(0, 1, 59, 359, 360, 419, 420, 421, 720, 1259, 1260, 1261, 1379, 1380, 1439).map { it.toString() }
    kind == "datetime" -> (0 until 40).map { "${DATES[rnd.nextInt(DATES.size)]}:${MINUTES[rnd.nextInt(MINUTES.size)]}" }
    kind.startsWith("enum:") -> enumClasses.getValue(kind.substring(5)).enumConstants.indices.map { it.toString() }
    kind.startsWith("sample:") -> (samples[kind.substring(7)]?.indices ?: IntRange.EMPTY).map { it.toString() }
    kind.startsWith("list:") || kind.startsWith("set:") -> {
        val ek = kind.substringAfter(':')
        val eg = if (ek == "date") NEAR_DATES.map { it.toString() } else grid(ek, name, rnd)
        val out = mutableListOf("")
        if (eg.isNotEmpty()) repeat(14) {
            val size = 1 + rnd.nextInt(5)
            val items = (0 until size).map { eg[rnd.nextInt(eg.size)] }
            out += (if (kind.startsWith("set:")) items.distinct() else items).joinToString(US.toString())
        }
        out
    }
    kind.startsWith("map:") -> {
        val (kk, vk) = kind.substring(4).split('|', limit = 2)
        val kg = if (kk == "date") NEAR_DATES.map { it.toString() } else grid(kk, name, rnd)
        val vg = grid(vk, if (kk == "long") "date" else name, rnd)
        val out = mutableListOf("")
        repeat(14) {
            val size = 1 + rnd.nextInt(5)
            out += (0 until size).map { kg[rnd.nextInt(kg.size)] }.distinct().joinToString(US.toString()) { it + RS + vg[rnd.nextInt(vg.size)] }
        }
        out
    }
    else -> error("no grid for $kind")
}

fun decode(kind: String, tok: String): Any? = when {
    kind.startsWith("opt:") -> if (tok == "nil") null else decode(kind.substring(4), tok)
    kind == "int" -> tok.toInt()
    kind == "long" -> tok.toLong()
    kind == "bool" -> tok == "true"
    kind == "float" -> tok.toFloat()
    kind == "str" -> unquote(tok)
    kind == "date" -> LocalDate.ofEpochDay(tok.toLong())
    kind == "instant" -> Instant.ofEpochMilli(tok.toLong())
    kind == "zone" -> ZoneId.of(ZONES[tok.toInt()])
    kind == "time" -> LocalTime.of(tok.toInt() / 60, tok.toInt() % 60)
    kind == "datetime" -> { val (d, m) = tok.split(':'); LocalDate.ofEpochDay(d.toLong()).atTime(m.toInt() / 60, m.toInt() % 60) }
    kind.startsWith("enum:") -> enumClasses.getValue(kind.substring(5)).enumConstants[tok.toInt()]
    kind.startsWith("sample:") -> samples.getValue(kind.substring(7))[tok.toInt()]
    kind.startsWith("list:") -> if (tok.isEmpty()) emptyList() else tok.split(US).map { decode(kind.substring(5), it) }
    kind.startsWith("set:") -> if (tok.isEmpty()) emptySet() else tok.split(US).map { decode(kind.substring(4), it) }.toCollection(LinkedHashSet())
    kind.startsWith("map:") -> {
        val (kk, vk) = kind.substring(4).split('|', limit = 2)
        if (tok.isEmpty()) emptyMap() else tok.split(US).associate { e -> val (k, v) = e.split(RS); decode(kk, k) to decode(vk, v) }
    }
    else -> error("cannot decode $kind")
}

// ---------------------------------------------------------------------------------------------
// Running

lateinit var calls: PrintWriter
lateinit var results: PrintWriter
var made = 0
var skipped = 0
val skippedBy = sortedMapOf<String, MutableList<String>>()

/** One call: [toks] are the receiver (if any) and then the parameters. Returns the result, or null if it threw. */
fun run(fn: Fn, kinds: List<String>, toks: List<String>, defaults: Boolean, storeAs: String?): Any? {
    val args = kinds.zip(toks).map { (k, t) -> decode(k, t) }
    val result = try {
        if (defaults) fn.callDefaults!!(args) else fn.call(args)
    } catch (e: Throwable) {
        skipped++
        val cause = (e as? java.lang.reflect.InvocationTargetException)?.targetException ?: e
        skippedBy.getOrPut(fn.id + ": " + cause.javaClass.simpleName) { mutableListOf() }.add(toks.joinToString(" "))
        return null
    }
    val id = if (defaults) fn.id + "@d" else fn.id
    val line = id + "\t" + toks.joinToString("\t")
    calls.println(if (storeAs != null) "S\t$storeAs\t$line" else "C\t$line")
    results.println(line.replace('\t', ' ') + "\t=> " + canon(result))
    made++
    return result
}

fun combos(grids: List<List<String>>, cap: Int, rnd: Random): Sequence<List<String>> {
    if (grids.any { it.isEmpty() }) return emptySequence()
    val total = grids.fold(1L) { acc, g -> (acc * g.size).coerceAtMost(Long.MAX_VALUE / 4096) }
    if (total <= cap) {
        return sequence {
            val idx = IntArray(grids.size)
            while (true) {
                yield(grids.indices.map { grids[it][idx[it]] })
                var i = grids.size - 1
                while (i >= 0 && ++idx[i] == grids[i].size) { idx[i] = 0; i-- }
                if (i < 0) break
            }
        }
    }
    return (0 until cap).asSequence().map { grids.map { g -> g[rnd.nextInt(g.size)] } }
}

val SAMPLE_COUNTS = mapOf(
    "LockPolicy.Snapshot" to 200, "SprigState" to 150, "RolloverEngine.DayInput" to 200, "GapRules.Input" to 600, "LockNotice.Input" to 800,
    "NightSetting" to 30, "PromiseDraft" to 60, "FormTile" to 21, "StreakRules.DayOutcome" to 8, "WeeklyGoalRules.Goal" to 30,
    "WeeklyDay.Goal" to 40, "HabitDraft" to 40, "LockWindowRules.Window" to 30, "PromiseItem" to 30, "ReminderPlan.Habit" to 16,
)
val CAPS = mapOf(
    "WeeklyGoalRules.week" to 6000, "RolloverEngine.rollover" to 3000, "StreakRules.apply" to 4000, "WelcomeLayout.spec" to 8000,
    "RecapSprig.spot" to 8000, "BreakSprig.spot" to 8000, "ReminderLadder.stepsFor" to 6000, "ReminderLadder.nextFiring" to 6000,
    "ReminderLadder.deadlineAhead" to 6000, "GiveUpTime.instantFor" to 6000, "LockWindowStart.instantFor" to 2000, "WeeklyDay.outcome" to 6000,
    "CollectionSprig.sprigTopDp" to 8000, "ReadySprig.sprigTopDp" to 8000, "LockPolicy.shouldLock" to 6000, "LockPolicy.lockScreenShouldStay" to 6000,
    "MustDoNotice.decide" to 4000, "ReminderPlan.decide" to 6000, "LockMode.of" to 100, "RecapOutcome.of" to 4000,
)

fun main(args: Array<String>) {
    val classesDir = File(args[0]); val outDir = File(args[1])
    val fns = discover(classesDir)
    calls = PrintWriter(File(outDir, "calls.tsv"), "UTF-8")
    results = PrintWriter(File(outDir, "kotlin.txt"), "UTF-8")

    // Samples that are not made by a constructor.
    samples["PetalShower"] = mutableListOf(MomentMotion.SHOWER, RecapMotion.SHOWER)
    samples["PetalShower.Petal"] = (MomentMotion.SHOWER.petals.take(6) + RecapMotion.SHOWER.petals.take(6)).toMutableList()

    // Constructed samples, in an order where a type's parameters already have samples.
    val ctors = fns.filter { it.form == "ctor" && it.id !in SKIP_AUTO }
    val pending = ctors.toMutableList()
    var progress = true
    while (pending.isNotEmpty() && progress) {
        progress = false
        val it = pending.iterator()
        while (it.hasNext()) {
            val fn = it.next()
            val needs = fn.params.flatMap { p -> Regex("sample:([A-Za-z.]+)").findAll(p.kind).map { m -> m.groupValues[1] }.toList() }
            if (needs.any { n -> samples[n].isNullOrEmpty() }) continue
            val rnd = Random(fn.id.hashCode().toLong())
            val grids = fn.params.map { p -> grid(p.kind, p.name, rnd) }
            val want = SAMPLE_COUNTS[fn.owner] ?: 16
            val list = samples.getOrPut(fn.owner) { mutableListOf() }
            var tries = 0
            if (grids.all { g -> g.isNotEmpty() }) while (list.size < want && tries++ < want * 20) {
                val toks = grids.map { g -> g[rnd.nextInt(g.size)] }
                run(fn, fn.params.map { p -> p.kind }, toks, false, fn.owner)?.let { r -> list += r }
            }
            if (fn.callDefaults != null) {
                val req = fn.params.filter { p -> !p.optional }
                val rg = req.map { p -> grid(p.kind, p.name, rnd) }
                if (rg.all { g -> g.isNotEmpty() }) repeat(6) {
                    run(fn, req.map { p -> p.kind }, rg.map { g -> g[rnd.nextInt(g.size)] }, true, fn.owner)?.let { r -> list += r }
                }
            }
            it.remove(); progress = true
        }
    }
    check(pending.isEmpty()) { "no samples for: ${pending.map { it.id }}" }

    // Real weeks, from the rule itself.
    val weekFn = fns.first { it.id == "WeeklyGoalRules.week" }
    run {
        val rnd = Random(7)
        val grids = weekFn.params.map { p -> grid(p.kind, p.name, rnd) }.toMutableList()
        grids[2] = NEAR_DATES.map { it.toString() }
        val list = samples.getValue("WeeklyGoalRules.Week")
        repeat(80) { run(weekFn, weekFn.params.map { it.kind }, grids.map { g -> g[rnd.nextInt(g.size)] }, false, "WeeklyGoalRules.Week")?.let { r -> list += r } }
    }
    // Goals and outputs that hold real weeks and real rollovers.
    for ((id, owner, n) in listOf(Triple("MustDoNotice.Goal.init", "MustDoNotice.Goal", 30), Triple("RolloverEngine.Output.init", "RolloverEngine.Output", 12))) {
        val fn = fns.first { it.id == id }; val rnd = Random(11)
        val grids = fn.params.map { p -> grid(p.kind, p.name, rnd) }
        repeat(n) { run(fn, fn.params.map { it.kind }, grids.map { g -> g[rnd.nextInt(g.size)] }, false, owner)?.let { r -> samples.getValue(owner) += r } }
    }
    val rollFn = fns.first { it.id == "RolloverEngine.rollover" }
    run {
        val rnd = Random(13)
        val grids = rollFn.params.map { p -> grid(p.kind, p.name, rnd) }
        repeat(30) { run(rollFn, rollFn.params.map { it.kind }, grids.map { g -> g[rnd.nextInt(g.size)] }, false, "RolloverEngine.Output")?.let { r -> samples.getValue("RolloverEngine.Output") += r } }
    }

    // Every member, over its grid.
    for (fn in fns) {
        if (fn.form == "ctor" || fn.id in SKIP_AUTO) continue
        val rnd = Random(fn.id.hashCode().toLong() xor 0x5DEECE66DL)
        val kinds = listOfNotNull(fn.recv) + fn.params.map { it.kind }
        val grids = (listOfNotNull(fn.recv?.let { grid(it, "self", rnd) }) + fn.params.map { grid(it.kind, it.name, rnd) })
        val cap = CAPS[fn.id] ?: 2500
        for (toks in combos(grids, cap, rnd)) run(fn, kinds, toks, false, null)
        if (fn.callDefaults != null) {
            val req = fn.params.filter { !it.optional }
            val rk = listOfNotNull(fn.recv) + req.map { it.kind }
            val rg = (listOfNotNull(fn.recv?.let { grid(it, "self", rnd) }) + req.map { grid(it.kind, it.name, rnd) })
            for (toks in combos(rg, 400, rnd)) run(fn, rk, toks, true, null)
        }
    }
    calls.close(); results.close()
    PrintWriter(File(outDir, "kotlin_manual.txt"), "UTF-8").use { manualScenarios(it) }

    // The API description.
    PrintWriter(File(outDir, "api.jsonl"), "UTF-8").use { w ->
        for (fn in fns) {
            val ps = fn.params.joinToString(",") { """{"name":"${it.name}","kind":"${it.kind}","optional":${it.optional}}""" }
            w.println("""{"id":"${fn.id}","owner":"${fn.owner}","name":"${fn.name}","form":"${fn.form}","recv":${fn.recv?.let { "\"$it\"" } ?: "null"},"params":[$ps],"ret":"${fn.ret}","skip":${fn.id in SKIP_AUTO},"defaults":${fn.callDefaults != null}}""")
        }
    }
    PrintWriter(File(outDir, "meta.txt"), "UTF-8").use { w ->
        w.println("members: ${fns.size}; calls made: $made; calls skipped because Kotlin threw: $skipped")
        w.println("sample types: " + sampleTypes.joinToString(" "))
        w.println("enums: " + enumClasses.keys.joinToString(" "))
        w.println("zones: " + ZONES.joinToString(" "))
        w.println("manual:"); manual.forEach { w.println("  $it") }
        w.println("threw:"); skippedBy.forEach { (k, v) -> w.println("  $k x${v.size}  e.g. ${v.first().take(160)}") }
    }
    println("members=${fns.size} calls=$made skipped=$skipped manual=${manual.size}")
}
