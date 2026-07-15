package main

import (
	"net/http"
	"net/url"

	"gitlab.intranet.opt/noc/witbe-plugins/api/utils"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

func GetWitbeDevices(token string) Devices {
	witbeDeviceUrl := utils.GetWitbeUrl("devices")
	requestName := "get Witbe devices"

	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, token)

	urlWithParams := utils.AddQueryParamToUrl(witbeDeviceUrl, queryParams)
	response, err := http.Get(urlWithParams)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}

	devicesResponse := WitbeDeviceResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &devicesResponse, requestName)
	return devicesResponse.Devices
}
