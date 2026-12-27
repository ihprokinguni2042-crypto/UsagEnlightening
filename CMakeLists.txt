cmake_minimum_required(VERSION 3.21)
project(UsagEnlightening VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2)
qt_standard_project_setup()

qt_add_library(usage_desktop_core STATIC
    ui/report.cpp ui/report.hpp
    ui/usagecontroller.cpp ui/usagecontroller.hpp
)
target_include_directories(usage_desktop_core PUBLIC ui)
target_link_libraries(usage_desktop_core PUBLIC Qt6::Core Qt6::Gui)

qt_add_executable(UsagEnlightening ui/main.cpp)
target_link_libraries(UsagEnlightening PRIVATE
    usage_desktop_core Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2
)

qt_add_resources(UsagEnlightening desktop_resources
    PREFIX "/"
    FILES
        ui/qml/Main.qml
        ui/qml/Theme.qml
        ui/qml/ActionButton.qml
        ui/qml/UsageMark.qml
        ui/qml/Overview.qml
        ui/qml/Timeline.qml
        ui/qml/History.qml
        ui/qml/Preferences.qml
        ui/qml/Capsule.qml
        ui/qml/GlassWaves.qml
        ui/qml/PeriodSelector.qml
        ui/qml/TubeBar.qml
        ui/qml/Island.qml
        ui/tests/smoke.json
)

include(CTest)
if(BUILD_TESTING)
    find_package(Qt6 6.5 REQUIRED COMPONENTS Test)
    qt_add_executable(usage_desktop_tests ui/tests/tst_desktop.cpp)
    target_link_libraries(usage_desktop_tests PRIVATE usage_desktop_core Qt6::Test)
    add_test(NAME desktop_backend_bridge COMMAND usage_desktop_tests)
    add_test(NAME desktop_qml_smoke COMMAND UsagEnlightening --smoke-test)
    set_tests_properties(desktop_backend_bridge desktop_qml_smoke PROPERTIES TIMEOUT 15)
    set_tests_properties(desktop_qml_smoke PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1"
    )
endif()
