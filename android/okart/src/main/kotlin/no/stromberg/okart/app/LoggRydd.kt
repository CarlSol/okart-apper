package no.stromberg.okart.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context

/** Sletter gamle spor én gang i døgnet, også når ingen åpner appen. Slås telefonen av og på, glemmer Android jobben til appen er åpnet igjen. Å huske den ville krevd en ny tillatelse. */
class LoggRydd : JobService() {
    override fun onStartJob(p: JobParameters): Boolean {
        val motor = LoggMotor.hent(this)
        motor.haand.post {
            motor.turer.rydd()
            jobFinished(p, false)
        }
        return true
    }

    override fun onStopJob(p: JobParameters): Boolean = false

    companion object {
        const val ID = 1
        private const val DOGN = 86_400_000L

        fun planlegg(ctx: Context) {
            val jobber = ctx.getSystemService(JobScheduler::class.java)
            if (jobber.getPendingJob(ID) == null) jobber.schedule(JobInfo.Builder(ID, ComponentName(ctx, LoggRydd::class.java)).setPeriodic(DOGN).build())
        }
    }
}
