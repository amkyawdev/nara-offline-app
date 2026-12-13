cmake_minimum_required(VERSION 3.22.1)
project(nara_streamcopy CXX)

add_library(nara_streamcopy SHARED stream_copy.cpp)

target_compile_features(nara_streamcopy PRIVATE cxx_std_17)
target_compile_options(nara_streamcopy PRIVATE -fvisibility=hidden -Wall -Wextra)

find_library(log-lib log)

target_link_libraries(nara_streamcopy ${log-lib} mediandk android)
