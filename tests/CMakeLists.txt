# Unit tests for the JSON parsers of the HTTP-based providers.
#
# We compile a separate test executable that links against the same Qt
# modules as the plugin (Core + Network for QNetworkRequest in the base
# class, plus Test). We pull the provider .cpp files in directly rather
# than linking the plugin shared library, because the plugin registers
# QML types and would bring a main() conflict via the Q_PLUGIN_METADATA.

set(PARSER_TEST_SOURCES
    test_parsers.cpp
    ${CMAKE_SOURCE_DIR}/src/provider.cpp
    ${CMAKE_SOURCE_DIR}/src/httpprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/zaiprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/minimaxprovider.cpp
    ${CMAKE_SOURCE_DIR}/src/logging.cpp
)

add_executable(test_parsers ${PARSER_TEST_SOURCES})
target_link_libraries(test_parsers PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Test
)
target_include_directories(test_parsers PRIVATE ${CMAKE_SOURCE_DIR}/src)

# QSettings writes to the user home under the test runner's UID. In CI
# this is a throwaway HOME; locally it touches ~/.config/aiusage which
# is also where the plasmoid writes, so tests are read-only for the
# parsers themselves.
include(CTest)
add_test(NAME parser_tests COMMAND test_parsers)
