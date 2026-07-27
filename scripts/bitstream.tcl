# Vivado project bitstream generation script
#   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
#
# Even more similar to the implementation step then the synthesis step is to
# the former, as Vivado treats generation of a bitstream file as an extra 'step'
# during implementation.

proc getenv {name} {
    if {![info exists ::env($name)]} {
        error "Environment variable '$name' not set. Aborting."
    }

    return $::env($name)
}

set xpr_file [getenv VIVADO_PROJECT_XPR]
set impl_run "impl_1"
set jobs [getenv VIVADO_JOBS]

open_project $xpr_file

launch_runs $impl_run -jobs $jobs -to_step write_bitstream
wait_on_run $impl_run

set status [get_property STATUS [get_runs $impl_run]]
set progress [get_property PROGRESS [get_runs $impl_run]]

if {$progress != "100%"} {
    error "Implementation run progress is not 100%. Implementation has likely failed."
}

puts "Implementation run completed. Status: $status"
close_project
exit 0
