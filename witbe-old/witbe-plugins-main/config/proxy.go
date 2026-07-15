package config

import "os"

func SetupProxyEnv() {
	os.Setenv("https_proxy", "http://srv-proxy.intranet.opt:3128")
	os.Setenv("no_proxy", "localhost,localhost4,127.0.0.1,intranet.opt,dmz.opt")
}
