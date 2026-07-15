package utils

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"

	"gitlab.intranet.opt/noc/witbe-plugins/api/model"
	"gitlab.intranet.opt/noc/witbe-plugins/config"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

const (
	WITBE_TOKEN_KEY    = "authentication_token"
	CENTREON_TOKEN_KEY = "X-AUTH-TOKEN"
)

func ConvertWitbeHttpResponseWithErrorHandling[T any](response *http.Response, convertedResponse *T, requestName string) {
	witbeError := model.WitbeHttpError{}
	convertHttpResponseWithErrorHandling(response, convertedResponse, &witbeError, requestName)
}

func ConvertCentreonHttpResponseWithErrorHandling[T any](response *http.Response, convertedResponse *T, requestName string) {
	centreonError := model.CentreonHttpError{}
	convertHttpResponseWithErrorHandling(response, convertedResponse, &centreonError, requestName)
}

func convertHttpResponseWithErrorHandling[T any](response *http.Response, convertedResponse *T, errorResponse error, requestName string) {
	body, err := io.ReadAll(response.Body)
	if err != nil {
		errorsHandler.HttpReadBodyError(convertedResponse, err)
	}
	if response.StatusCode == 401 {
		errorsHandler.HttpUnauthoriseError(errorResponse, requestName)
	}
	if response.StatusCode == 403 {
		errorsHandler.HttpForbiddenError(errorResponse, requestName)
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		err := json.Unmarshal(body, errorResponse)
		if err != nil {
			errorsHandler.HttpConvertResponseError(requestName, err)
		}
		errorsHandler.HttpResponseError(errorResponse.Error())
	}

	if response.StatusCode != 204 {
		err := json.Unmarshal(body, convertedResponse)
		if err != nil {
			errorsHandler.HttpConvertResponseError(requestName, err)
		}
	}
}

func GetWitbeUrl(uri string) string {
	baseUrl := config.WITBE_URL

	if baseUrl == "" {
		errorsHandler.EnvNotSetError("WITBE_URL")
	}
	return fmt.Sprintf("%s/%s", baseUrl, uri)
}

func GetCentreonUrl(uri string) string {
	baseUrl := config.CENTREON_URL

	if baseUrl == "" {
		errorsHandler.EnvNotSetError("CENTREON_URL")
	}
	return fmt.Sprintf("%s/%s", baseUrl, uri)
}

func AddQueryParamToUrl(url string, queryParams url.Values) string {
	return fmt.Sprintf("%s?%s", url, queryParams.Encode())
}
