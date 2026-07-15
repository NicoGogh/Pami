package main

import (
	"gitlab.intranet.opt/noc/witbe-plugins/api/auth"
	"gitlab.intranet.opt/noc/witbe-plugins/config"
)

func main() {
	config.SetupProxyEnv()
	flags := GetFlag()

	witbeToken := auth.CreateNewSession()

	stopSession := make(chan bool)
	go auth.KeepSessionActive(witbeToken, stopSession)

	centreonToken := auth.GetCentreonToken()

	witbeApi := &WitbeApi{
		baseUrl: config.WITBE_URL,
		token:   witbeToken,
	}

	centreonApi := &CentreonApi{
		baseUrl: config.CENTREON_URL,
		token:   centreonToken,
	}

	tasks := witbeApi.GetTasks()

	report := new(Report)
	report.TaskNb = len(tasks)

	centreonTestDatas := tasks.GetCentreonTestDatas(centreonApi, report)
	report.CentreonTaskNb = len(centreonTestDatas)

	centreonTestDatas.SetWitbeData(witbeApi, flags.GetMetricsToAvoid(), flags.HasNoMetrics, report, config.DURATION_RETRY_TIMEOUT, config.DURATION_BETWEEN_RETRY)

	ressources := centreonTestDatas.MapToRessources()

	ressources.SendDataToCentreon(centreonApi)

	auth.StopSessionActive(stopSession)
	auth.CloseSession(witbeToken)

	report.PrintReportWithExitCode()
}
