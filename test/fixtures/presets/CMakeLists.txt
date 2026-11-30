cmake_minimum_required(VERSION 3.21)
project(cmake_flow_presets_fixture LANGUAGES CXX)

add_executable(hello main.cpp)

enable_testing()
add_test(NAME hello-runs COMMAND hello)
