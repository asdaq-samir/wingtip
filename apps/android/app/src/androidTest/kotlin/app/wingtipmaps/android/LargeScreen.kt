package app.wingtipmaps.android

/**
 * A test of the tablet's, the foldable's and the desktop window's layout,
 * which CI also runs on its tablet emulator (ci.yml's android-device,
 * tablet: these alone there, the whole set on the phone). One that
 * needs the window itself wide checks so and is skipped where it is not.
 */
@Target(AnnotationTarget.CLASS)
@Retention(AnnotationRetention.RUNTIME)
annotation class LargeScreen
