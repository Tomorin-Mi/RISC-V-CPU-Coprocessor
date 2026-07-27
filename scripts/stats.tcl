# Vivado project statistics extraction script
#   - Written by z5488646 for the UNSW COMP3211 design project, 26T1.
#
# This script is a bit different. It assumes that implementation has succeeded, and
# hence simply extracts some important numbers that we can output into a JSON file
# and parse (pretty print) using a Python script.

proc getenv {name} {
    if {![info exists ::env($name)]} {
        error "Environment variable '$name' not set. Aborting."
    }

    return $::env($name)
}

set xpr_file [getenv VIVADO_PROJECT_XPR]
set impl_run "impl_1"

open_project $xpr_file
open_run $impl_run

set wns [get_property STATS.WNS [get_runs $impl_run]]
set tns [get_property STATS.TNS [get_runs $impl_run]]
set whs [get_property STATS.WHS [get_runs $impl_run]]
set ths [get_property STATS.THS [get_runs $impl_run]]
set luts_used [llength [get_cells -hierarchical -filter {PRIMITIVE_TYPE =~ LUT* }]]
set ffs_used [llength [get_cells -hierarchical -filter {PRIMITIVE_TYPE =~ FF* }]]
set brams_used [llength [get_cells -hierarchical -filter {PRIMITIVE_TYPE =~ BRAM* }]]

set fp [open "impl_stats.json" w]
puts $fp "{"
puts $fp "  \"wns\": $wns,"
puts $fp "  \"tns\": $tns,"
puts $fp "  \"whs\": $whs,"
puts $fp "  \"ths\": $ths,"
puts $fp "  \"luts\": $luts_used,"
puts $fp "  \"ffs\": $ffs_used,"
puts $fp "  \"brams\": $brams_used"
puts $fp "}"

close $fp