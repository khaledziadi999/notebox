cmake_minimum_required(VERSION 3.18.1)
project("notebox_sec")

add_library(
    notebox_sec
    SHARED
    notebox_sec.cpp
)

set_target_properties(notebox_sec PROPERTIES
    CXX_STANDARD 17
    CXX_STANDARD_REQUIRED ON
    CXX_VISIBILITY_PRESET hidden
)
