package main

import (
	"net/http"
	"net/url"

	"gitlab.intranet.opt/noc/witbe-plugins/api/utils"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

func GetWitbeRobot(token string) Robots {
	robotUrl := utils.GetWitbeUrl("robots")
	requestName := "get witbe robots"
	queryParams := url.Values{}
	queryParams.Add("summary", "1")
	queryParams.Add(utils.WITBE_TOKEN_KEY, token)

	urlWithParams := utils.AddQueryParamToUrl(robotUrl, queryParams)
	response, err := http.Get(urlWithParams)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}

	robotsResponse := WitbeRobotResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &robotsResponse, requestName)
	return robotsResponse.Robots
}
