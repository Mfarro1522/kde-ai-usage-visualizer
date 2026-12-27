# Source lists shared by the Plasma plugin, the Windows app and the tests.
#
# Everything in AIUSAGE_BACKEND_SOURCES is portable Qt. AIUSAGE_PLATFORM_SOURCES
# is the one directory that differs per OS (see src/platform/platform.h).

set(_src ${CMAKE_CURRENT_LIST_DIR}/../src)

if(WIN32)
    set(_platform ${_src}/platform/windows)
    set(AIUSAGE_PLATFORM_SOURCES ${_platform}/platform_windows.cpp)
    set(AIUSAGE_PLATFORM_LIBS advapi32 crypt32 iphlpapi ws2_32)
    set(AIUSAGE_PTY_LIBS "")
else()
    set(_platform ${_src}/platform/linux)
    set(AIUSAGE_PLATFORM_SOURCES ${_platform}/platform_linux.cpp)
    set(AIUSAGE_PLATFORM_LIBS "")
    # openpty / login_tty live in libutil on Linux.
    set(AIUSAGE_PTY_LIBS "")
    if(NOT APPLE)
        find_library(UTIL_LIB util)
        if(UTIL_LIB)
            set(AIUSAGE_PTY_LIBS ${UTIL_LIB})
        endif()
    endif()
endif()

# The header is listed because AUTOMOC only finds one on its own when it sits
# next to a .cpp of the same name.
set(AIUSAGE_PTY_SOURCES ${_src}/ptysession.h ${_platform}/ptysession.cpp)

set(AIUSAGE_BACKEND_SOURCES
    ${_src}/provider.cpp
    ${_src}/httpprovider.cpp
    ${_src}/zaiprovider.cpp
    ${_src}/minimaxprovider.cpp
    ${_src}/codexprovider.cpp
    ${_src}/claudeprovider.cpp
    ${_src}/antigravityprovider.cpp
    ${_src}/opencodeprovider.cpp
    ${_src}/providerregistry.cpp
    ${_src}/quoparsers.cpp
    ${_src}/logging.cpp
    ${_src}/qmltypes.cpp
    ${_src}/updatemanager.cpp
    ${AIUSAGE_PLATFORM_SOURCES}
    ${AIUSAGE_PTY_SOURCES}
)
