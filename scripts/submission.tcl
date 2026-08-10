# Vivado project ejection script
#   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
#
# This script handles 'ejecting' our project into Vivado by creating a project file for it that can be graphically
# opened. This allows using Vivado graphically despite our project not using Vivado, particularly important for RTL
# elaboration/schematic viewing, synthesis and implementation schematic viewing, and several other tasks required
# when actually synthesizing our design to an FPGA.
#
# For now, this assumes it was called by the makefile, hence values are all read in from this.

proc getenv {name} {
    if {![info exists ::env($name)]} {
        error "Environment variable $name not set. Aborting."
    }

    return $::env($name)
}

set project_name [getenv "VIVADO_PROJECT_NAME"]
set project_dir [file normalize [getenv "VIVADO_PROJECT_DIRECTORY"]]
set part_name [getenv "VIVADO_PART_NAME"]
set top_level_module [getenv "TOP_LEVEL_MODULE_NAME"]

set design_src_root [file normalize [getenv "VIVADO_DESIGN_SRC_ROOT"]]
set constr_src_root [file normalize [getenv "VIVADO_CONSTR_SRC_ROOT"]]

create_project $project_name $project_dir -part $part_name -force

set design_srcs [list]

# Annoyingly TCL doesn't have a recursive glob, so this has to be a function.
proc find_files {directory pattern} {
    set result [list]

    foreach entry [glob -nocomplain -directory $directory *] {
        if {[file isdirectory $entry]} {
            lappend result {*}[find_files $entry $pattern]
        } elseif {[string match $pattern [file tail $entry]]} {
            lappend result $entry
        }
    }

    return $result
}

set vhdl_files [find_files $design_src_root "*.vhd"]
set constr_files [find_files $constr_src_root "*.xdc"]

if {[llength $vhdl_files] == 0} {
    error "Did not find any design source files. Aborting."
} elseif {[llength $constr_files] == 0} {
    error "Did not find any constraint files. Aborting."
} else {
    puts "Found [llength $vhdl_files] design source file(s):"
    foreach entry $vhdl_files {
        puts "  $entry"
    }
    puts "Found [llength $constr_files] constraint file(s):"
    foreach entry $constr_files {
        puts "  $entry"
    }
}

import_files -norecurse -fileset [current_fileset] $vhdl_files
import_files -norecurse -fileset [get_filesets constrs_1] $constr_files

foreach file $vhdl_files {
    set file_obj [get_files -quiet [file normalize $file]]
    if {[llength $file_obj] > 0} {
        set_property FILE_TYPE {VHDL 2008} $file_obj
    }
}

set_property top $top_level_module [current_fileset]

update_compile_order -fileset sources_1
close_project