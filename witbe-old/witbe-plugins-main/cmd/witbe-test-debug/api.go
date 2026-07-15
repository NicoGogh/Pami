package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"time"

	"gitlab.intranet.opt/noc/witbe-plugins/api/model"
	"gitlab.intranet.opt/noc/witbe-plugins/api/utils"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

type CentreonClient interface {
	GetHostsByHostName(hostName string) Hosts
	PostRessources(ressourceBody RessourceBody)
}

type WitbeClient interface {
	GetTasks() Tasks
	GetTaskInstances(scenarioId string) Instances
	GetTaskResults(runId string) (Paths, error)
}

type CentreonApi struct {
	baseUrl string
	token   string
}

func (ca *CentreonApi) GetHostsByHostName(hostName string) Hosts {
	centreonHostUrl := fmt.Sprintf("%s/%s", ca.baseUrl, "monitoring/hosts")
	mapSearch := map[string]string{
		"host.name": hostName,
	}

	jsonSearch, _ := json.Marshal(mapSearch)
	requestName := "centreon monitoring"
	queryParams := url.Values{}
	queryParams.Add("show_service", "true")
	queryParams.Add("search", string(jsonSearch))

	urlWithParams := utils.AddQueryParamToUrl(centreonHostUrl, queryParams)

	request, err := http.NewRequest("GET", urlWithParams, nil)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	request.Header.Add(utils.CENTREON_TOKEN_KEY, ca.token)
	client := &http.Client{}
	response, err := client.Do(request)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	defer response.Body.Close()
	hostResponse := CentreonHostResponse{}
	utils.ConvertCentreonHttpResponseWithErrorHandling(response, &hostResponse, requestName)
	return hostResponse.Result
}

func (ca *CentreonApi) PostRessources(ressourceBody RessourceBody) {
	centreonResourceUrl := fmt.Sprintf("%s/%s", ca.baseUrl, "monitoring/resources/submit")

	jsonBody, err := json.Marshal(ressourceBody)
	if err != nil {
		errorsHandler.JsonMarshalError("ressource", err)
	}
	jsonBodyBuffer := bytes.NewReader(jsonBody)
	request, err := http.NewRequest("POST", centreonResourceUrl, jsonBodyBuffer)
	if err != nil {
		errorsHandler.HttpRequestError("add ressources", err)
	}
	request.Header.Add(utils.CENTREON_TOKEN_KEY, ca.token)
	client := &http.Client{}
	response, err := client.Do(request)
	if err != nil {
		errorsHandler.HttpRequestError("add ressources", err)
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		body, _ := io.ReadAll(response.Body)
		errorsResponse := model.CentreonHttpError{}
		json.Unmarshal(body, &errorsResponse)
		errorsHandler.HttpResponseError(errorsResponse.Error())
	}
}

type WitbeApi struct {
	baseUrl string
	token   string
}

func (wa *WitbeApi) GetTasks() Tasks {
	witbeTaskUrl := fmt.Sprintf("%s/%s", wa.baseUrl, "tasks")
	requestName := "Get witbe tasks"

	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, wa.token)
	queryParams.Add("summary", "1")

	urlWithParams := utils.AddQueryParamToUrl(witbeTaskUrl, queryParams)

	response, err := http.Get(urlWithParams)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}

	defer response.Body.Close()

	tasksResponse := WitbeTasksResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &tasksResponse, requestName)
	return tasksResponse.Tasks
}

func (wa *WitbeApi) GetTaskInstances(scenarioId string) Instances {
	witbeTaskInstanceUrl := fmt.Sprintf("%s/%s", wa.baseUrl, "tasks/"+scenarioId+"/instances")
	requestName := "Get task instances"

	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, wa.token)

	urlWithParams := utils.AddQueryParamToUrl(witbeTaskInstanceUrl, queryParams)

	response, err := http.Get(urlWithParams)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	defer response.Body.Close()
	taskInstances := WitbeTaskInstanceResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &taskInstances, requestName)
	return taskInstances.Instances
}

func (wa *WitbeApi) GetTaskResults(runId string) (Paths, error) {
	witbeTaskResultUrl := fmt.Sprintf("%s/%s", wa.baseUrl, "metrics/results/"+runId)
	requestName := "Get task instances"

	now := time.Now()
	beginTime := now.Add(-24*time.Hour).Unix() * 1000
	endTime := now.Unix() * 1000

	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, wa.token)
	queryParams.Add("begin", strconv.FormatInt(beginTime, 10))
	queryParams.Add("end", strconv.FormatInt(endTime, 10))

	urlWithParams := utils.AddQueryParamToUrl(witbeTaskResultUrl, queryParams)

	response, err := http.Get(urlWithParams)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	defer response.Body.Close()
	metrics := WitbeMetricsResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &metrics, requestName)
	if len(metrics.Scenario.Path) == 0 {
		return metrics.Scenario.Path, fmt.Errorf("impossible de récupérer les tests pour le runId : %s", runId)
	}
	return metrics.Scenario.Path, nil
}
