package main

import (
	"strings"
)

const (
	TASK_SEPARATOR = "-"
)

type WitbeTasksResponse struct {
	Tasks Tasks `json:"tasks"`
}

type Tasks []Task

func (tasks Tasks) GetValidFormatTasks() Tasks {
	validTasks := Tasks{}
	for _, task := range tasks {
		if task.HasValidFormat() {
			validTasks = append(validTasks, task)
		}
	}
	return validTasks
}

func (tasks Tasks) GetCentreonTestDatas(centronClient CentreonClient, report *Report) TestDatas {
	validTasks := tasks.GetValidFormatTasks()
	testDatas := TestDatas{}

	for _, validTask := range validTasks {
        hostName := validTask.GetHostName()
        serviceName := validTask.GetServiceName()
        fmt.Println("Analyse du couple Host/Service :", hostName, "/", serviceName)
		hostName := validTask.GetHostName()
		serviceName := validTask.GetServiceName()
		if testDatas.hasSameHostAndService(hostName, serviceName) {
			continue
		}
		hosts := centronClient.GetHostsByHostName(hostName)
		hostId, hostErr := hosts.GetHostId(hostName)
        fmt.Println("Résultat GetHostId:", hostId, "Erreur:", hostErr)
		serviceId, serviceErr := hosts.GetServiceId(hostName, serviceName)
        fmt.Println("Résultat GetServiceId:", serviceId, "Erreur:", serviceErr)
		if hostErr == nil && serviceErr != nil {
			report.TasksNotFound = append(report.TasksNotFound, validTask)
			continue
		}
		if hostErr == nil && serviceErr == nil {
			testDatas = append(testDatas, TestData{
				ScenarioId:  validTask.Id,
				HostName:    validTask.GetHostName(),
				HostId:      hostId,
				ServiceName: validTask.GetServiceName(),
				ServiceId:   serviceId,
			})
		}
	}
	return testDatas
}

type Task struct {
	Id   string `json:"id"`
	Name string `json:"name"`
}

func (t Task) HasValidFormat() bool {
	if !strings.Contains(t.Name, TASK_SEPARATOR) {
		return false
	}

	if strings.HasPrefix(t.Name, "DEV"+TASK_SEPARATOR) {
		return false
	}

	splitName := strings.SplitN(t.Name, TASK_SEPARATOR, 2)

	if len(splitName) != 2 && len(splitName[0]) == 0 && len(splitName[1]) == 0 {
		return false
	}

	return true
}

func (t Task) GetHostName() string {
	return strings.TrimSpace(strings.SplitN(t.Name, TASK_SEPARATOR, 2)[0])
}

func (t Task) GetServiceName() string {
	return strings.TrimSpace(strings.SplitN(t.Name, TASK_SEPARATOR, 2)[1])
}
