package com.focustrack.app

import android.content.Context
import android.content.Intent
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.HealthConnectFeatures
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.BloodPressureRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.FloorsClimbedRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.HydrationRecord
import androidx.health.connect.client.records.OxygenSaturationRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.RespiratoryRateRecord
import androidx.health.connect.client.records.RestingHeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.TotalCaloriesBurnedRecord
import androidx.health.connect.client.records.Vo2MaxRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.request.AggregateGroupByDurationRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.Instant
import kotlin.reflect.KClass

/**
 * Reads health data from Android's Health Connect, where the phone's own step
 * counter, Samsung Health and most watches put what they measure. Read only.
 */
class HealthReader(private val context: Context) {
    companion object {
        private val types: List<KClass<out Record>> = listOf(
            StepsRecord::class,
            DistanceRecord::class,
            ActiveCaloriesBurnedRecord::class,
            ExerciseSessionRecord::class,
            SleepSessionRecord::class,
            HeartRateRecord::class,
            RestingHeartRateRecord::class,
            HeartRateVariabilityRmssdRecord::class,
            OxygenSaturationRecord::class,
            FloorsClimbedRecord::class,
            TotalCaloriesBurnedRecord::class,
            RespiratoryRateRecord::class,
            Vo2MaxRecord::class,
            WeightRecord::class,
            BloodPressureRecord::class,
            HydrationRecord::class,
        )
        private val reads = types.map { HealthPermission.getReadPermission(it) }.toSet()

        private val exerciseNames = mapOf(
            ExerciseSessionRecord.EXERCISE_TYPE_WALKING to "Walking",
            ExerciseSessionRecord.EXERCISE_TYPE_RUNNING to "Running",
            ExerciseSessionRecord.EXERCISE_TYPE_RUNNING_TREADMILL to "Treadmill",
            ExerciseSessionRecord.EXERCISE_TYPE_BIKING to "Cycling",
            ExerciseSessionRecord.EXERCISE_TYPE_BIKING_STATIONARY to "Stationary bike",
            ExerciseSessionRecord.EXERCISE_TYPE_HIKING to "Hiking",
            ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_POOL to "Swimming",
            ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_OPEN_WATER to "Swimming",
            ExerciseSessionRecord.EXERCISE_TYPE_YOGA to "Yoga",
            ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING to "Strength training",
            ExerciseSessionRecord.EXERCISE_TYPE_WEIGHTLIFTING to "Weightlifting",
            ExerciseSessionRecord.EXERCISE_TYPE_SOCCER to "Football",
            ExerciseSessionRecord.EXERCISE_TYPE_BASKETBALL to "Basketball",
        )
    }

    private fun client(): HealthConnectClient? =
        if (HealthConnectClient.getSdkStatus(context) == HealthConnectClient.SDK_AVAILABLE) {
            HealthConnectClient.getOrCreate(context)
        } else null

    private fun background(client: HealthConnectClient) =
        client.features.getFeatureStatus(
            HealthConnectFeatures.FEATURE_READ_HEALTH_DATA_IN_BACKGROUND
        ) == HealthConnectFeatures.FEATURE_STATUS_AVAILABLE

    /** "missing", "none" (nothing allowed yet) or "ready". */
    fun status(): String {
        val client = client() ?: return "missing"
        return try {
            val granted = runBlocking { client.permissionController.getGrantedPermissions() }
            if (granted.any { it in reads }) "ready" else "none"
        } catch (_: Exception) {
            "none"
        }
    }

    /** What to ask for, or null without Health Connect. */
    fun wanted(): Set<String>? {
        val client = client() ?: return null
        return reads + if (background(client)) {
            setOf(HealthPermission.PERMISSION_READ_HEALTH_DATA_IN_BACKGROUND)
        } else emptySet()
    }

    /** Before Android 14, Health Connect is an app with a screen for this. */
    fun permissionScreen(wanted: Set<String>): Intent =
        PermissionController.createRequestPermissionResultContract()
            .createIntent(context, wanted)

    /**
     * One day as HealthDay in health_day.dart reads it. Null when nothing may
     * be read now, which includes the background if that wasn't allowed.
     */
    fun day(from: Long, to: Long): JSONObject? {
        val client = client() ?: return null
        return try {
            runBlocking { read(client, from, to) }
        } catch (_: Exception) {
            null
        }
    }

    private suspend fun read(client: HealthConnectClient, from: Long, to: Long): JSONObject? {
        val granted = client.permissionController.getGrantedPermissions()
        fun may(type: KClass<out Record>) = HealthPermission.getReadPermission(type) in granted
        if (types.none(::may)) return null

        val start = Instant.ofEpochMilli(from)
        val end = minOf(Instant.ofEpochMilli(to), Instant.now())
        if (!end.isAfter(start)) return null
        val range = TimeRangeFilter.between(start, end)
        val out = JSONObject().put("day", from)
        val sources = LinkedHashSet<String>()

        val metrics = buildSet {
            if (may(StepsRecord::class)) add(StepsRecord.COUNT_TOTAL)
            if (may(DistanceRecord::class)) add(DistanceRecord.DISTANCE_TOTAL)
            if (may(ActiveCaloriesBurnedRecord::class)) {
                add(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL)
            }
            if (may(HeartRateRecord::class)) {
                add(HeartRateRecord.BPM_AVG)
                add(HeartRateRecord.BPM_MIN)
                add(HeartRateRecord.BPM_MAX)
            }
            if (may(RestingHeartRateRecord::class)) add(RestingHeartRateRecord.BPM_AVG)
            if (may(FloorsClimbedRecord::class)) add(FloorsClimbedRecord.FLOORS_CLIMBED_TOTAL)
            if (may(TotalCaloriesBurnedRecord::class)) add(TotalCaloriesBurnedRecord.ENERGY_TOTAL)
            if (may(HydrationRecord::class)) add(HydrationRecord.VOLUME_TOTAL)
        }
        if (metrics.isNotEmpty()) {
            // Totals come from Android, which doesn't count a step twice when
            // the phone and a watch both saw it.
            val total = client.aggregate(AggregateRequest(metrics, range))
            out.putOpt("steps", total[StepsRecord.COUNT_TOTAL])
            out.putOpt("distance", total[DistanceRecord.DISTANCE_TOTAL]?.inMeters)
            out.putOpt("calories", total[ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL]?.inKilocalories)
            out.putOpt("heartAvg", total[HeartRateRecord.BPM_AVG])
            out.putOpt("heartMin", total[HeartRateRecord.BPM_MIN])
            out.putOpt("heartMax", total[HeartRateRecord.BPM_MAX])
            out.putOpt("heartRest", total[RestingHeartRateRecord.BPM_AVG])
            out.putOpt("floors", total[FloorsClimbedRecord.FLOORS_CLIMBED_TOTAL])
            out.putOpt("allCalories", total[TotalCaloriesBurnedRecord.ENERGY_TOTAL]?.inKilocalories)
            out.putOpt("water", total[HydrationRecord.VOLUME_TOTAL]?.inLiters)
            total.dataOrigins.forEach { sources += it.packageName }
        }

        if (may(StepsRecord::class)) {
            val minutes = JSONArray()
            client.aggregateGroupByDuration(
                AggregateGroupByDurationRequest(
                    setOf(StepsRecord.COUNT_TOTAL), range, Duration.ofMinutes(1)
                )
            ).forEach { slice ->
                val steps = slice.result[StepsRecord.COUNT_TOTAL] ?: 0
                val minute = Duration.between(start, slice.startTime).toMinutes()
                if (steps > 0) minutes.put(JSONArray().put(minute).put(steps))
            }
            out.put("minutes", minutes)
        }

        if (may(HeartRateVariabilityRmssdRecord::class)) {
            val values = client.readRecords(
                ReadRecordsRequest(HeartRateVariabilityRmssdRecord::class, range)
            ).records.map { it.heartRateVariabilityMillis }
            if (values.isNotEmpty()) out.put("hrv", values.average())
        }
        if (may(OxygenSaturationRecord::class)) {
            val values = client.readRecords(
                ReadRecordsRequest(OxygenSaturationRecord::class, range)
            ).records.map { it.percentage.value }
            if (values.isNotEmpty()) out.put("oxygen", values.average())
        }

        if (may(RespiratoryRateRecord::class)) {
            val values = client.readRecords(
                ReadRecordsRequest(RespiratoryRateRecord::class, range)
            ).records.map { it.rate }
            if (values.isNotEmpty()) out.put("breathing", values.average())
        }
        if (may(HeartRateRecord::class)) {
            val hours = JSONArray()
            client.aggregateGroupByDuration(
                AggregateGroupByDurationRequest(
                    setOf(HeartRateRecord.BPM_MIN, HeartRateRecord.BPM_MAX), range, Duration.ofHours(1)
                )
            ).forEach { slice ->
                val low = slice.result[HeartRateRecord.BPM_MIN]
                val high = slice.result[HeartRateRecord.BPM_MAX]
                if (low != null && high != null) {
                    val hour = Duration.between(start, slice.startTime).toHours()
                    hours.put(JSONArray().put(hour).put(low).put(high))
                }
            }
            out.put("heartHours", hours)
        }

        // Taken now and then, so the newest of the last 30 days stands.
        suspend fun <T : Record> newest(type: KClass<T>): T? =
            if (!may(type)) null else client.readRecords(
                ReadRecordsRequest(
                    type, TimeRangeFilter.between(end.minus(Duration.ofDays(30)), end),
                    ascendingOrder = false, pageSize = 1
                )
            ).records.firstOrNull()
        newest(Vo2MaxRecord::class)?.let { out.put("vo2max", it.vo2MillilitersPerMinuteKilogram) }
        newest(WeightRecord::class)?.let { out.put("weight", it.weight.inKilograms) }
        newest(BloodPressureRecord::class)?.let {
            out.put("systolic", it.systolic.inMillimetersOfMercury)
            out.put("diastolic", it.diastolic.inMillimetersOfMercury)
        }

        if (may(SleepSessionRecord::class)) {
            // A night counts for the day it ended, so look back past midnight.
            val nights = client.readRecords(
                ReadRecordsRequest(
                    SleepSessionRecord::class,
                    TimeRangeFilter.between(start.minus(Duration.ofHours(18)), end)
                )
            ).records.filter { it.endTime > start && it.endTime <= end }
            val sleep = JSONArray()
            for (night in nights) {
                fun time(vararg stages: Int) = night.stages
                    .filter { it.stage in stages }
                    .sumOf { Duration.between(it.startTime, it.endTime).toMillis() }
                val awake = time(
                    SleepSessionRecord.STAGE_TYPE_AWAKE,
                    SleepSessionRecord.STAGE_TYPE_AWAKE_IN_BED,
                    SleepSessionRecord.STAGE_TYPE_OUT_OF_BED,
                )
                val deep = time(SleepSessionRecord.STAGE_TYPE_DEEP)
                val rem = time(SleepSessionRecord.STAGE_TYPE_REM)
                sleep.put(
                    JSONObject()
                        .put("start", night.startTime.toEpochMilli())
                        .put("end", night.endTime.toEpochMilli())
                        .put("asleep", Duration.between(night.startTime, night.endTime).toMillis() - awake)
                        .putOpt("deep", deep.takeIf { it > 0 })
                        .putOpt("rem", rem.takeIf { it > 0 })
                )
                sources += night.metadata.dataOrigin.packageName
            }
            out.put("sleep", sleep)
        }

        if (may(ExerciseSessionRecord::class)) {
            val workouts = JSONArray()
            client.readRecords(ReadRecordsRequest(ExerciseSessionRecord::class, range)).records.forEach {
                workouts.put(
                    JSONObject()
                        .put("name", it.title ?: exerciseNames[it.exerciseType] ?: "Workout")
                        .put("start", it.startTime.toEpochMilli())
                        .put("end", it.endTime.toEpochMilli())
                )
                sources += it.metadata.dataOrigin.packageName
            }
            out.put("workouts", workouts)
        }

        out.put("sources", JSONArray(sources.map(::sourceName).distinct()))
        return out
    }

    private fun sourceName(app: String): String = try {
        val pm = context.packageManager
        // Steps the phone counted itself come from "android" or a made-up name.
        if (app == "android") "This phone"
        else pm.getApplicationLabel(pm.getApplicationInfo(app, 0)).toString()
    } catch (_: Exception) {
        "This phone"
    }
}
