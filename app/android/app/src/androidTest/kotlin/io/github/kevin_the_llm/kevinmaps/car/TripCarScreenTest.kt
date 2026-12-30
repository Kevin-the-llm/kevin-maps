package io.github.kevin_the_llm.kevinmaps.car

import android.Manifest
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.media.ImageReader
import androidx.car.app.AppManager
import androidx.car.app.SurfaceContainer
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.car.app.testing.ScreenController
import androidx.car.app.testing.TestAppManager
import androidx.car.app.testing.TestCarContext
import androidx.lifecycle.Lifecycle
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import io.github.kevin_the_llm.kevinmaps.MapsEngine
import io.github.kevin_the_llm.kevinmaps.TripGuide
import java.io.File
import kotlin.math.abs
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

private const val WIDTH = 800
private const val HEIGHT = 480
private const val DOTS_PER_INCH = 160
private const val TIMEOUT_MILLISECONDS = 60_000L

/** Comes from car_desk.dart, so it shows that the app's Dart side runs without a screen. */
private const val SIGN_IN_FIRST = "Sign in to Kevin Maps on your phone first."

/** The line of the route is much more than this, and the arrow or a letter much less. */
private const val PIXELS_OF_A_ROUTE = 1000

/**
 * Opens the car's screen while the phone's app is closed, starts a trip as the Dart side does, and
 * looks at what the car would show. There is no server, so
 * the map has the route and no roads. scripts/qa-phone.sh puts the phone at the route's start.
 */
@RunWith(AndroidJUnit4::class)
class TripCarScreenTest {
    @get:Rule
    val permission: GrantPermissionRule = GrantPermissionRule.grant(
        Manifest.permission.ACCESS_FINE_LOCATION,
        Manifest.permission.POST_NOTIFICATIONS,
    )

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val surface = ImageReader.newInstance(WIDTH, HEIGHT, PixelFormat.RGBA_8888, 3)
    private lateinit var guide: TripGuide
    private lateinit var car: TestCarContext
    private lateinit var controller: ScreenController
    private var pictureCount = 0

    @Before
    fun openScreen() = onMainThread {
        val engine = MapsEngine.get(instrumentation.targetContext)
        guide = engine.tripGuide
        car = TestCarContext.createCarContext(instrumentation.targetContext)
        controller = ScreenController(TripCarScreen(car, guide, engine.carLine))
        controller.moveToState(Lifecycle.State.RESUMED)
    }

    @After
    fun closeScreen() = onMainThread {
        controller.moveToState(Lifecycle.State.DESTROYED)
        guide.stop()
        surface.close()
    }

    @Test
    fun showsTheTripOfThePhone() {
        waitUntil("the app answers that nobody is signed in") { problem() == SIGN_IN_FIRST }

        onMainThread {
            guide.start(SHORT_ROUTE, mapServer = "http://127.0.0.1:9")
            val callback = (car.getCarService(AppManager::class.java) as TestAppManager).surfaceCallback!!
            callback.onSurfaceAvailable(SurfaceContainer(surface.surface, WIDTH, HEIGHT, DOTS_PER_INCH))
            callback.onVisibleAreaChanged(Rect(WIDTH / 3, 0, WIDTH, HEIGHT))
        }

        waitUntil("the next turn shows") { nextTurn() == "East 4th Street" }
        waitUntil("the route shows on the map") { countRoutePixels() > PIXELS_OF_A_ROUTE }

        onMainThread { guide.stop() }
        waitUntil("the trip is gone") { problem() == SIGN_IN_FIRST }
    }

    private fun problem(): String? = (currentTemplate() as? MessageTemplate)?.message?.toString()

    private fun nextTurn(): String? {
        val template = currentTemplate() as? NavigationTemplate ?: return null
        val turn = template.navigationInfo as? RoutingInfo ?: return null
        return turn.currentStep?.cue?.toString()
    }

    private fun currentTemplate(): Template {
        lateinit var template: Template
        onMainThread { template = controller.screen.onGetTemplate() }
        return template
    }

    private fun countRoutePixels(): Int {
        val picture = takePicture() ?: return 0
        val pixels = IntArray(WIDTH * HEIGHT)
        picture.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)
        return pixels.count(::isRouteColor)
    }

    private fun isRouteColor(pixel: Int): Boolean {
        val difference = abs(Color.red(pixel) - Color.red(dayColors.route)) +
            abs(Color.green(pixel) - Color.green(dayColors.route)) +
            abs(Color.blue(pixel) - Color.blue(dayColors.route))
        return difference < 12
    }

    /** Returns null when the map drew nothing new. Keeps the picture with the test's results. */
    private fun takePicture(): Bitmap? {
        surface.acquireLatestImage()?.use { image ->
            val plane = image.planes.single()
            val rowWidth = plane.rowStride / plane.pixelStride
            val picture = Bitmap.createBitmap(rowWidth, HEIGHT, Bitmap.Config.ARGB_8888)
            picture.copyPixelsFromBuffer(plane.buffer)
            pictureCount++
            save(picture)
            return picture
        }
        return null
    }

    private fun save(picture: Bitmap) {
        val folder = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir") ?: return
        File(folder, "car-screen.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun waitUntil(what: String, isTrue: () -> Boolean) {
        val giveUpAt = System.currentTimeMillis() + TIMEOUT_MILLISECONDS
        while (!isTrue()) {
            assertTrue("It took too long until $what, with $pictureCount pictures.", System.currentTimeMillis() < giveUpAt)
            Thread.sleep(200)
        }
    }

    private fun onMainThread(action: () -> Unit) = instrumentation.runOnMainSync(action)
}
