package io.github.aaronified.tippani.listen

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import io.github.aaronified.tippani.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/// Schedules the download job. On Android 14 and later it is a user-initiated data transfer job, which the
/// system shows with a notification and lets run while the person's download goes on; it is not a foreground
/// service. Before that, and when the system refuses a user-initiated job (the app is not visible, as when a
/// paused download waits for Wi-Fi), it is an ordinary job with the same network rule.
object DownloadJobs {
    const val JOB_ID = 4801

    fun schedule(context: Context) {
        val app = context.applicationContext
        val scheduler = app.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        val wifiOnly = ListenGraph.store(app).settings.wifiOnly
        val component = ComponentName(app, DownloadJobService::class.java)
        val network = if (wifiOnly) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY
        if (Build.VERSION.SDK_INT >= 34) {
            try {
                val info = JobInfo.Builder(JOB_ID, component)
                    .setRequiredNetworkType(network)
                    .setUserInitiated(true)
                    .setEstimatedNetworkBytes(JobInfo.NETWORK_BYTES_UNKNOWN.toLong(), 0L)
                    .build()
                if (scheduler.schedule(info) == JobScheduler.RESULT_SUCCESS) return
            } catch (e: Exception) {
                // Not allowed from here: fall back to an ordinary job below.
            }
        }
        scheduler.schedule(JobInfo.Builder(JOB_ID, component).setRequiredNetworkType(network).setPersisted(false).build())
    }
}

/// Runs [DownloadManager.runQueue] for the system. It stops with the job (the system may stop it) and
/// asks to run again; what is on disk is kept and the next run resumes from it with `Range`.
class DownloadJobService : JobService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var job: Job? = null
    private var listener: ((List<Map<String, Any?>>) -> Unit)? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val manager = DownloadGraph.manager(this)
        notify(params, manager.snapshot())
        val l: (List<Map<String, Any?>>) -> Unit = { notify(params, it) }
        listener = l
        DownloadHub.addListener(l)
        job = scope.launch {
            try {
                manager.runQueue()
            } finally {
                DownloadHub.removeListener(l)
                // Waiting for Wi-Fi is the one stop a person did not choose: ask for a job that waits for it.
                val again = manager.hasWork()
                jobFinished(params, false)
                if (again) DownloadJobs.schedule(this@DownloadJobService)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        listener?.let { DownloadHub.removeListener(it) }
        job?.cancel()
        return DownloadGraph.manager(this).hasWork()
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    private fun notify(params: JobParameters, list: List<Map<String, Any?>>) {
        if (Build.VERSION.SDK_INT < 34) return
        val active = list.firstOrNull { it["state"] == "downloading" } ?: list.firstOrNull { it["state"] == "queued" }
        val done = (active?.get("bytesDone") as? Number)?.toLong() ?: 0L
        val total = (active?.get("bytesTotal") as? Number)?.toLong() ?: 0L
        val title = (active?.get("title") as? String).orEmpty()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.listen_download_channel_name), NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
        val n = Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(getString(R.string.listen_download_title))
            .setContentText(if (title.isEmpty()) getString(R.string.listen_download_waiting) else title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .apply {
                if (total > 0) setProgress(100, (done * 100 / total).toInt().coerceIn(0, 100), false) else setProgress(0, 0, true)
            }
            .build()
        try {
            setNotification(params, NOTIFICATION_ID, n, JOB_END_NOTIFICATION_POLICY_DETACH)
        } catch (e: Exception) {
            // An ordinary job has no notification to set.
        }
    }

    private companion object {
        const val CHANNEL = "listen_downloads"
        const val NOTIFICATION_ID = 4802
    }
}
