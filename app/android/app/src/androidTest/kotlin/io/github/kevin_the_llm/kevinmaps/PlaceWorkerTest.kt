package io.github.kevin_the_llm.kevinmaps

import android.Manifest
import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Reports a place while the app has no screen. scripts/qa-phone.sh tells the phone where it is. */
@RunWith(AndroidJUnit4::class)
@SdkSuppress(minSdkVersion = Build.VERSION_CODES.Q)
class PlaceWorkerTest {
    @get:Rule
    val permission: GrantPermissionRule = GrantPermissionRule.grant(
        Manifest.permission.ACCESS_COARSE_LOCATION,
        Manifest.permission.ACCESS_FINE_LOCATION,
        Manifest.permission.ACCESS_BACKGROUND_LOCATION,
    )

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /** The Dart side ends the sharing when nobody is signed in, which shows that it got the report. */
    @Test
    fun reportsWithoutAScreen() {
        SharingChoice(context).write("""{"people": [{"id": "s1", "name": "Sam"}], "until": null}""")

        assertTrue("The Dart side did not hear the report.", runBlocking { reportPlace(context) })

        assertNull(SharingChoice(context).read())
    }
}
