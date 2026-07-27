# Vivado project implementation script
#   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
#
# Almost the same as the synthesis script, but the impl run instead.

proc getenv {name} {
    if {![info exists ::env($name)]} {
        error "Environment variable '$name' not set. Aborting."
    }

    return $::env($name)
}

set xpr_file [getenv VIVADO_PROJECT_XPR]
# We won't worry about giving this a name and instead rely on Vivado creating
# this when we use create_project.
set impl_run "impl_1"
set jobs [getenv VIVADO_JOBS]

open_project $xpr_file

reset_run $impl_run
launch_runs $impl_run -jobs $jobs
wait_on_run $impl_run

set status [get_property STATUS [get_runs $impl_run]]
set progress [get_property PROGRESS [get_runs $impl_run]]

if {$progress != "100%"} {
    error "Implementation run progress is not 100%. Implementation has likely failed."
}

puts "Implementation run completed. Status: $status"
close_project
exit 0
