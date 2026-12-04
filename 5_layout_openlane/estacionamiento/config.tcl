# Configuración de OpenLane (versión Tcl, para OpenLane 1 antiguo).
# Es la misma que config.json; OpenLane usa solo una de las dos.
set ::env(DESIGN_NAME)   "estacionamiento_asic"
set ::env(VERILOG_FILES) [glob $::env(DESIGN_DIR)/src/*.v]
set ::env(CLOCK_PORT)    "clk"
set ::env(CLOCK_PERIOD)  "20"
set ::env(FP_CORE_UTIL)  40
