# =============================================================
# Cross‑platform Qt / qmake project file
# Platforms: macOS, Linux, Windows, Android, iOS
# =============================================================


TEMPLATE = app
TARGET = launch


QT       += core gui network

greaterThan(QT_MAJOR_VERSION, 4): QT += widgets

TARGET = launch
TEMPLATE = app
CONFIG+= c++17 sdk_no_version_check

SOURCES += main.cpp\
        mainwindow.cpp \
    settings.cpp \
    installwizard.cpp \
    installwizard_setup.cpp \
    installwizard_finished.cpp \
    installwizard_patch.cpp \
    installwizard_eula.cpp \
    installwizard_copy.cpp \
    filecopy.cpp \
    quakeutils.cpp \
    fileextract.cpp \
    minizip/ioapi.c \
    minizip/unzip.c

HEADERS  += mainwindow.h \
    settings.h \
    installwizard.h \
    installwizard_setup.h \
    installwizard_finished.h \
    installwizard_patch.h \
    installwizard_eula.h \
    installwizard_copy.h \
    filecopy.h \
    quakeutils.h \
    fileextract.h \
    minizip/ioapi.h \
    minizip/unzip.h

FORMS    += mainwindow.ui \
    installwizard.ui \
    installwizard_setup.ui \
    installwizard_finished.ui \
    installwizard_patch.ui \
    installwizard_eula.ui \
    installwizard_copy.ui

OTHER_FILES += \
    README.md \
    ekron.png \
    iolICO.png

RESOURCES += \
    imgs.qrc

# mac os x doesn't have fopen64 for minizip
# mac os x (qt5 at least), needs explicit zlib linking
macx:DEFINES += USE_FILE32API
macx:LIBS += -lz

# ---------------- Windows ----------------
win32 {
message(Building for Windows)
QT += widgets
RC_FILE = launch.rc
DEFINES += PLATFORM_WINDOWS
}


# ---------------- Linux ----------------
unix:!android:!ios {
message(Building for Linux)
QT += widgets
DEFINES += PLATFORM_LINUX
}


# ---------------- Android ----------------
android {
message(Building for Android)
QT += androidextras
ANDROID_PACKAGE_SOURCE_DIR = android
DEFINES += PLATFORM_ANDROID
}


# ---------------- iOS ----------------
ios {
message(Building for iOS)
CONFIG += iphoneos
QMAKE_INFO_PLIST = ios/Info.plist
DEFINES += PLATFORM_IOS
}


# -------------------------------------------------------------
# Install rules (desktop only)
# -------------------------------------------------------------
unix:!android:!ios {
target.path = /usr/local/bin
INSTALLS += target
}
