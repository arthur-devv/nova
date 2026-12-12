import QtQuick
import QtTest
import "../lock/LockLogic.js" as Logic

TestCase {
    name: "LockLogic"
    when: false

    function test_AT08_display_name() {
        compare(Logic.displayName("ada:x:1000:1000:Ada Example,,,:/home/ada:/bin/bash\n", "ada"), "Ada Example")
        compare(Logic.displayName("ada:x:1000:1000::/home/ada:/bin/bash", "ada"), "ada")
        compare(Logic.displayName("ada:x:1000:1000: ,,,:/home/ada:/bin/bash", "ada"), "ada")
        compare(Logic.displayName("", "ada"), "ada")
        compare(Logic.displayName("garbage", "ada"), "ada")
    }

    function test_login_validation() {
        verify(Logic.validLogin("ada"))
        verify(!Logic.validLogin("-x"))
        verify(!Logic.validLogin("a b"))
        verify(!Logic.validLogin(""))
    }

    function test_wallpaper_path() {
        compare(Logic.wallpaperPath("/a/b.png\n"), "/a/b.png")
        compare(Logic.wallpaperPath("b.png"), "")
        compare(Logic.wallpaperPath(null), "")
    }

    function test_twelve_hour() {
        verify(!Logic.uses12Hour("HH:mm"))
        verify(Logic.uses12Hour("h:mm AP"))
        verify(Logic.uses12Hour("h:mm a"))
    }
}
