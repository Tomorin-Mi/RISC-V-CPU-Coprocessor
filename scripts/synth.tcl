# Vivado project synthesis script
#   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
#
# This script handles synthesizing our project, having (presumably) already been ejected.
# This was definitely not derived from reverse-engineering the equivalent script that Vivado
# automatically generates, then spending a hilarious amount of time learning how project mode
# works (hence how to do it *properly*).

proc getenv {name} {
    if {![info exists ::env($name)]} {
        error "Environment variable '$name' not set. Aborting."
    }

    return $::env($name)
}

set xpr_file [getenv VIVADO_PROJECT_XPR]
# We won't worry about giving this a name and instead rely on Vivado creating
# this when we use create_project.
set synth_run "synth_1"
set jobs [getenv VIVADO_JOBS]

open_project $xpr_file

reset_run $synth_run
launch_runs $synth_run -jobs $jobs
wait_on_run $synth_run

set status [get_property STATUS [get_runs $synth_run]]
set progress [get_property PROGRESS [get_runs $synth_run]]

if {$progress != "100%"} {
    error "Synthesis run progress is not 100%. Synthesis has likely failed."
}

puts "Synthesis run completed. Status: $status"
close_project
exit 0
