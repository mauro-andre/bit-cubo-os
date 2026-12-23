set(BITCUBO_WEB_HOST_SRCS
  host_app.cc
  host_app.h
  host_client.cc
  host_client.h
  host_dialog.cc
  host_dialog.h
  host_ipc.cc
  host_ipc.h
  host_main.cc
  host_registry.cc
  host_registry.h
  host_window.cc
  host_window.h
)

if(NOT OS_LINUX)
  message(FATAL_ERROR "bitcubo-web host is Linux-only")
endif()

set(CEF_TARGET "bitcubo-web-host")
ADD_LOGICAL_TARGET("libcef_lib" "${CEF_LIB_DEBUG}" "${CEF_LIB_RELEASE}")
SET_CEF_TARGET_OUT_DIR()

add_executable(${CEF_TARGET} ${BITCUBO_WEB_HOST_SRCS})
SET_EXECUTABLE_TARGET_PROPERTIES(${CEF_TARGET})
set_target_properties(${CEF_TARGET} PROPERTIES CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON)
add_dependencies(${CEF_TARGET} libcef_dll_wrapper)
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK3 REQUIRED gtk+-3.0)
target_include_directories(${CEF_TARGET} PRIVATE ${GTK3_INCLUDE_DIRS})
target_compile_options(${CEF_TARGET} PRIVATE ${GTK3_CFLAGS_OTHER})
target_link_libraries(${CEF_TARGET} libcef_lib libcef_dll_wrapper ${CEF_STANDARD_LIBS} ${GTK3_LIBRARIES})
set_target_properties(${CEF_TARGET} PROPERTIES INSTALL_RPATH "$ORIGIN")
set_target_properties(${CEF_TARGET} PROPERTIES BUILD_WITH_INSTALL_RPATH TRUE)
set_target_properties(${CEF_TARGET} PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CEF_TARGET_OUT_DIR})
COPY_FILES("${CEF_TARGET}" "${CEF_BINARY_FILES}" "${CEF_BINARY_DIR}" "${CEF_TARGET_OUT_DIR}")
COPY_FILES("${CEF_TARGET}" "${CEF_RESOURCE_FILES}" "${CEF_RESOURCE_DIR}" "${CEF_TARGET_OUT_DIR}")
