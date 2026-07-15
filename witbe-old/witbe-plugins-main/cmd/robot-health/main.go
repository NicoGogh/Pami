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
	robots := GetWitbeRobot(token)
	robotsStatus, _ := robots.GetStatusAndMessage()
	pluginOutput := robots.GetPluginOutput()
	fmt.Println(pluginOutput)
	auth.CloseSession(token)
	os.Exit(robotsStatus)
}
