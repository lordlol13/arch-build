#
# ~/.bash_profile
#

[[ -f ~/.bashrc ]] && . ~/.bashrc

if [ -z "$WAYLAND_DISPLAY" ] && [ "$XDG_VTNR" = 1 ]; then
    export AQ_DRM_DEVICES="/home/aloha/.config/hypr/intel-igpu"
    export LIBVA_DRIVER_NAME="iHD"
    export __EGL_VENDOR_LIBRARY_FILENAMES="/usr/share/glvnd/egl_vendor.d/50_mesa.json"
    export VK_DRIVER_FILES="/usr/share/vulkan/icd.d/intel_icd.json"
    exec start-hyprland
fi
