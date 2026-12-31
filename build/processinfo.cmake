# usage: shipyard-cmake -DSDK=... -DRECIPES=... -DOUTPUT=... -P build/processinfo.cmake
cmake_minimum_required(VERSION 3.19)
include("$ENV{SHIPYARD_SCRIPTS}/../MavericksSDKMetadata.cmake")
mavericks_materialize_sdk_metadata(overlay SDK "${SDK}" RECIPES "${RECIPES}"
    IDS foundation-processinfo-version-v1 OUTPUT_DIR "${OUTPUT}")
execute_process(COMMAND "${CMAKE_COMMAND}" -E echo "${overlay}")
