cmake_minimum_required(VERSION 3.23)
project(BiTech VERSION 0.0.1 LANGUAGES CXX)

add_executable(bi-tech apps/cli/main.cpp)
target_compile_features(bi-tech PRIVATE cxx_std_20)
set_target_properties(bi-tech PROPERTIES CXX_EXTENSIONS OFF)
target_compile_definitions(bi-tech PRIVATE BITECH_VERSION="${PROJECT_VERSION}")

include(CTest)
if(BUILD_TESTING)
    add_test(NAME cli_help COMMAND bi-tech --help)
    set_tests_properties(cli_help PROPERTIES PASS_REGULAR_EXPRESSION "Kullanım")

    add_test(NAME cli_version COMMAND bi-tech --version)
    set_tests_properties(cli_version PROPERTIES PASS_REGULAR_EXPRESSION "Bi-Tech ${PROJECT_VERSION}")

    add_test(NAME cli_doctor COMMAND bi-tech doctor --db "${CMAKE_SOURCE_DIR}/BiTech/knowledge.db")
    set_tests_properties(cli_doctor PROPERTIES PASS_REGULAR_EXPRESSION "SQLite başlığı geçerli")

    add_test(NAME cli_doctor_different_cwd COMMAND bi-tech doctor --db "${CMAKE_SOURCE_DIR}/BiTech/knowledge.db")
    set_tests_properties(cli_doctor_different_cwd PROPERTIES
        WORKING_DIRECTORY "${CMAKE_BINARY_DIR}"
        PASS_REGULAR_EXPRESSION "SQLite başlığı geçerli")

    add_test(NAME cli_doctor_missing_db COMMAND bi-tech doctor --db "${CMAKE_BINARY_DIR}/does-not-exist.db")
    set_tests_properties(cli_doctor_missing_db PROPERTIES
        PASS_REGULAR_EXPRESSION "bulunamadı"
        SKIP_RETURN_CODE 99)
    # Create test fixture for invalid header
    file(WRITE "${CMAKE_BINARY_DIR}/corrupt.db" "NOT_A_VALID_SQLITE_HEADER")
    add_test(NAME cli_doctor_invalid_header COMMAND bi-tech doctor --db "${CMAKE_BINARY_DIR}/corrupt.db")
    set_tests_properties(cli_doctor_invalid_header PROPERTIES
        PASS_REGULAR_EXPRESSION "geçersiz başlık")

    # Directory path simulates inaccessible/non-regular file
    add_test(NAME cli_doctor_inaccessible_db COMMAND bi-tech doctor --db "${CMAKE_BINARY_DIR}")
    set_tests_properties(cli_doctor_inaccessible_db PROPERTIES
        PASS_REGULAR_EXPRESSION "okunabilir dosya değil")

    add_test(NAME cli_doctor_invalid_args COMMAND bi-tech doctor --unknown-flag)
    set_tests_properties(cli_doctor_invalid_args PROPERTIES
        PASS_REGULAR_EXPRESSION "Geçersiz doctor argümanı")

    # Verify exact exit codes via cmake script wrapper
    file(WRITE "${CMAKE_BINARY_DIR}/check_exit_code.cmake" [=[
        execute_process(COMMAND "${BIN}" doctor --db "${DB_PATH}" RESULT_VARIABLE RC OUTPUT_QUIET ERROR_QUIET)
        if(NOT RC EQUAL EXPECTED)
            message(FATAL_ERROR "Expected exit code ${EXPECTED} but got ${RC} for ${DB_PATH}")
        endif()
    ]=])
    add_test(NAME cli_exit_missing COMMAND "${CMAKE_COMMAND}" -DBIN=$<TARGET_FILE:bi-tech> -DDB_PATH=${CMAKE_BINARY_DIR}/does-not-exist.db -DEXPECTED=1 -P "${CMAKE_BINARY_DIR}/check_exit_code.cmake")
    add_test(NAME cli_exit_corrupt COMMAND "${CMAKE_COMMAND}" -DBIN=$<TARGET_FILE:bi-tech> -DDB_PATH=${CMAKE_BINARY_DIR}/corrupt.db -DEXPECTED=3 -P "${CMAKE_BINARY_DIR}/check_exit_code.cmake")
    add_test(NAME cli_exit_inaccessible COMMAND "${CMAKE_COMMAND}" -DBIN=$<TARGET_FILE:bi-tech> -DDB_PATH=${CMAKE_BINARY_DIR} -DEXPECTED=1 -P "${CMAKE_BINARY_DIR}/check_exit_code.cmake")
    add_test(NAME cli_exit_valid COMMAND "${CMAKE_COMMAND}" -DBIN=$<TARGET_FILE:bi-tech> -DDB_PATH=${CMAKE_SOURCE_DIR}/BiTech/knowledge.db -DEXPECTED=0 -P "${CMAKE_BINARY_DIR}/check_exit_code.cmake")

    add_executable(test_utf8_codec apps/android/app/src/main/cpp/test_utf8_codec.cpp)
    target_compile_features(test_utf8_codec PRIVATE cxx_std_20)
    target_include_directories(test_utf8_codec PRIVATE apps/android/app/src/main/cpp)
    add_test(NAME jni_utf8_codec COMMAND test_utf8_codec)
endif()
