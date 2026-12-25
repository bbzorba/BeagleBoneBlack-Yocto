FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
# the certificate that updates are checked against comes from keys/
FILESEXTRAPATHS:prepend = "${@os.path.abspath(d.getVar('BBB_KEYS'))}:"
RAUC_KEYRING_FILE = "ca.cert.pem"
