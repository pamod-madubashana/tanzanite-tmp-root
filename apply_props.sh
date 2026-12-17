getprop > /sdcard/prop_backup_full.txt
R=/data/adb/ksu/bin/resetprop
$R -p -v persist.sys.background_blur_supported true
$R -p -v persist.sys.background_blur_status_default true
$R -p -v persist.sys.advanced_visual_release 4
$R -p -v persist.sys.bionic_material_supported true
$R -p -v persist.sys.computility.cpulevel 6
$R -p -v persist.sys.computility.gpulevel 6
settings put secure background_blur_enable 1
settings put global task_stack_view_layout_style 3
am force-stop com.mi.android.globallauncher
echo PROPS_APPLIED
