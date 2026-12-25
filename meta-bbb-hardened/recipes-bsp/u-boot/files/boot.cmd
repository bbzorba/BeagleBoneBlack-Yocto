# Chooses system A (partition 2) or B (partition 3). RAUC sets BOOT_ORDER and the tries left; each start uses up one,
# "rauc status mark-good" (after the health check) gives them back. No try left: the other system starts.
test -n "${BOOT_ORDER}" || setenv BOOT_ORDER "A B"
test -n "${BOOT_A_LEFT}" || setenv BOOT_A_LEFT 3
test -n "${BOOT_B_LEFT}" || setenv BOOT_B_LEFT 3
test -n "${bbb_fdt}" || setenv bbb_fdt am335x-boneblack.dtb
test -n "${bbb_console}" || setenv bbb_console ttyS0,115200
setenv slot
for s in ${BOOT_ORDER}; do
  if test "x${slot}" = "x"; then
    if test "${s}" = "A" && test ${BOOT_A_LEFT} -gt 0; then
      setexpr BOOT_A_LEFT ${BOOT_A_LEFT} - 1
      setenv slot A
      setenv part 2
    fi
    if test "${s}" = "B" && test ${BOOT_B_LEFT} -gt 0; then
      setexpr BOOT_B_LEFT ${BOOT_B_LEFT} - 1
      setenv slot B
      setenv part 3
    fi
  fi
done
if test "x${slot}" = "x"; then
  echo "No system has a try left, starting over"
  setenv BOOT_A_LEFT 3
  setenv BOOT_B_LEFT 3
  saveenv
  reset
fi
saveenv
echo "Starting system ${slot}, tries left: A ${BOOT_A_LEFT}, B ${BOOT_B_LEFT}"
part uuid mmc 0:${part} rootuuid
setenv bootargs console=${bbb_console} root=PARTUUID=${rootuuid} rootfstype=ext4 rootwait ro panic=10 rauc.slot=${slot} ${bbb_args}
if load mmc 0:${part} ${kernel_addr_r} /boot/zImage; then
  if test "${bbb_fdt}" = "none"; then
    bootz ${kernel_addr_r} - ${fdtcontroladdr}
  elif load mmc 0:${part} ${fdt_addr_r} /boot/${bbb_fdt}; then
    bootz ${kernel_addr_r} - ${fdt_addr_r}
  fi
fi
echo "System ${slot} did not start"
reset
