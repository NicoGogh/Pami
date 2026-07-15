package auth

import (
	"bytes"
	"encoding/json"
	"net/http"

	"gitlab.intranet.opt/noc/witbe-plugins/api/utils"
	"gitlab.intranet.opt/noc/witbe-plugins/config"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

type CentreonAuthBody struct {
	Security Security `json:"security"`
}

type Security struct {
	Credentials Credentials `json:"credentials"`
}

type Credentials struct {
	Login    string `json:"login"`
	Password string `json:"password"`
}

type CentreonAuthResponse struct {
	Security Token `json:"security"`
}

type Token struct {
	Token string `json:"token"`
}

func GetCentreonToken() string {
	authUrl := utils.GetCentreonUrl("login")
	authBody := getCentreonAuthBody()
	requestName := "centreon authentication"
	response, err := http.Post(authUrl, "application/json", authBody)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	defer response.Body.Close()
	authResponse := CentreonAuthResponse{}
	utils.ConvertCentreonHttpResponseWithErrorHandling(response, &authResponse, requestName)
	return authResponse.Security.Token
}

func getCentreonAuthBody() *bytes.Buffer {
	login := config.CENTREON_LOGIN
	password := config.CENTREON_PASSWORD

	if login == "" {
		errorsHandler.EnvNotSetError("CENTREON_LOGIN")
	}

	if password == "" {
		errorsHandler.EnvNotSetError("CENTREON_PASSWORD")
	}

	authBody := CentreonAuthBody{
		Security: Security{
			Credentials: Credentials{
				Login:    login,
				Password: password,
			},
		},
	}

	authJson, err := json.Marshal(authBody)

	if err != nil {
		errorsHandler.JsonMarshalError("authentification Centreon body", err)
	}

	return bytes.NewBuffer(authJson)
}
