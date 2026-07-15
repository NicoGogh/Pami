package main

import (
	"time"
)

type WitbeTaskInstanceResponse struct {
	Instances Instances `json:"instances"`
}

type Instances []Instance

func (instances Instances) GetLastRunUuid() string {
	lastRunUuid := ""
	var lastRunDate *time.Time = nil
	for _, instance := range instances {
		runDate, _ := instance.RunInfos.GetLastRunDate()
		if lastRunDate != nil && runDate != nil {
			if runDate.After(*lastRunDate) {
				lastRunUuid = instance.RunInfos.LastRunUuid
				lastRunDate = runDate
			}
		}
		if lastRunUuid == "" {
			lastRunUuid = instance.RunInfos.LastRunUuid
			lastRunDate = runDate
		}
	}
	return lastRunUuid
}

type Instance struct {
	Id       string   `json:"id"`
	RunInfos RunInfos `json:"run_infos"`
}

type RunInfos struct {
	LastRunUuid string `json:"last_run_uuid"`
	LastRunDate string `json:"last_run_date"`
}

func (runInfos RunInfos) GetLastRunDate() (*time.Time, error) {
	runDate, err := time.Parse("2006-01-02T15:04:05", runInfos.LastRunDate)
	if err != nil {
		return nil, err
	}

	return &runDate, nil
}
