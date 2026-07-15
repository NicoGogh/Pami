package main

import (
	"time"

	"gitlab.intranet.opt/noc/witbe-plugins/format"
)

type TestDatas []TestData

func (tds TestDatas) SetWitbeData(witbeClient WitbeClient, metricsToAvoid []string, hasNoMetrics bool, report *Report, retryTimeOut time.Duration, durationBetweenRetry time.Duration) {
	for i := 0; i < len(tds); i++ {
		tds[i].SetWitbeData(witbeClient, metricsToAvoid, hasNoMetrics, report, retryTimeOut, durationBetweenRetry)
	}

	start := time.Now()
	for tds.HasRetry() {
		if time.Since(start) >= retryTimeOut {
			report.SetTestsNotDones(tds)
			report.SetTestWithNoRunId(tds)
			break
		}
		time.Sleep(durationBetweenRetry)
		for i := 0; i < len(tds); i++ {
			if !tds[i].HasRetry {
				continue
			}
			tds[i].SetWitbeData(witbeClient, metricsToAvoid, hasNoMetrics, report, retryTimeOut, durationBetweenRetry)
		}
	}
}

func (tds TestDatas) HasRetry() bool {
	hasRetry := false
	for _, testData := range tds {
		if testData.HasRetry {
			hasRetry = true
			break
		}
	}
	return hasRetry
}

func (tds TestDatas) MapToRessources() *Ressources {
	var ressources Ressources

	for _, testData := range tds {
		if testData.HasRetry {
			continue
		}
		ressource := testData.MapToRessource()
		ressources = append(ressources, *ressource)
	}

	return &ressources
}

func (tds TestDatas) hasSameHostAndService(hostName string, serviceName string) bool {
	for _, td := range tds {
		if td.HostName == hostName && td.ServiceName == serviceName {
			return true
		}
	}
	return false
}

type TestData struct {
	ScenarioId  string
	HostName    string
	HostId      int
	ServiceName string
	ServiceId   int
	RunId       string
	StatusCode  int
	Message     string
	Metrics     string
	HasRetry    bool
}

func (td *TestData) SetRunId(witbeClient WitbeClient) {
	taskInstances := witbeClient.GetTaskInstances(td.ScenarioId)
	td.RunId = taskInstances.GetLastRunUuid()
}

func (td *TestData) SetValuesFromTests(witbeClient WitbeClient, metricsToAvoid []string, hasNoMetrics bool, report *Report) {
	results, err := witbeClient.GetTaskResults(td.RunId)
	if err != nil {
		td.HasRetry = true
		return
	} else {
		td.HasRetry = false
	}
	if !hasNoMetrics {
		kpis := results.GetKpis(metricsToAvoid)
		td.Metrics = format.MetricsOutput(kpis)
	}

	statusCode, message := results.GetStatusAndMessage(report)
	td.StatusCode = statusCode
	td.Message = message
}

func (td *TestData) SetWitbeData(witbeClient WitbeClient, metricsToAvoid []string, hasNoMetrics bool, report *Report, retryTimeOut time.Duration, durationBetweenRetry time.Duration) {
	td.SetRunId(witbeClient)
	if td.RunId == "" {
		td.HasRetry = true
		return
	}
	td.SetValuesFromTests(witbeClient, metricsToAvoid, hasNoMetrics, report)
}

func (td TestData) MapToRessource() *Ressource {
	return &Ressource{
		Id:     td.ServiceId,
		Type:   "service",
		Status: td.StatusCode,
		Parent: Parent{
			Id: td.HostId,
		},
		Output:          td.Message,
		PerformanceData: td.Metrics,
	}
}
