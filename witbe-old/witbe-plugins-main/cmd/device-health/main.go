package main

import (
	"fmt"
	"os"

	"gitlab.intranet.opt/noc/witbe-plugins/api/auth"
	"gitlab.intranet.opt/noc/witbe-plugins/config"
)

func main() {
	config.SetupProxyEnv()
	token := auth.CreateNewSession()
	devices := GetWitbeDevices(token)
	deviceStatus, _ := devices.GetStatusAndMessage()
	pluginOutput := devices.GetPluginOutput()
	fmt.Println(pluginOutput)
	auth.CloseSession(token)
	os.Exit(deviceStatus)
}
