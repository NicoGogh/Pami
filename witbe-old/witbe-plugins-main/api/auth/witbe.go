package auth

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/url"
	"time"

	"gitlab.intranet.opt/noc/witbe-plugins/api/utils"
	"gitlab.intranet.opt/noc/witbe-plugins/config"
	"gitlab.intranet.opt/noc/witbe-plugins/errorsHandler"
)

type witbeAuthBody struct {
	AdminUser witbeIdentifiant `json:"admin_user"`
}

type witbeIdentifiant struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

type WitbeAuthResponse struct {
	Token  string `json:"authentication_token"`
	UserId string `json:"user_id"`
}

func CreateNewSession() string {
	sessionUrl := utils.GetWitbeUrl("sessions")
	authBody := getAuthBody()
	requestName := "authentification Witbe"
	response, err := http.Post(sessionUrl, "application/json", authBody)
	if err != nil {
		errorsHandler.HttpRequestError(requestName, err)
	}
	defer response.Body.Close()

	authResponse := WitbeAuthResponse{}
	utils.ConvertWitbeHttpResponseWithErrorHandling(response, &authResponse, requestName)
	return authResponse.Token
}

func CloseSession(token string) {
	sessionUrl := utils.GetWitbeUrl("sessions")
	client := &http.Client{}

	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, token)

	urlWithToken := utils.AddQueryParamToUrl(sessionUrl, queryParams)

	request, err := http.NewRequest("DELETE", urlWithToken, nil)
	if err != nil {
		errorsHandler.HttpRequestError("close witbe session", err)
	}

	client.Do(request)
}

func KeepSessionActive(token string, stopChan chan bool) {
	ticker := time.NewTicker(config.DURATION_BETWEEN_HEARTBEAT)
	for {
		select {
		case <-stopChan:
			return
		case <-ticker.C:
			sendHeartbeat(token)
		}
	}
}

func StopSessionActive(stopChan chan<- bool) {
	stopChan <- true
}

func sendHeartbeat(token string) {
	heartbeatUrl := utils.GetWitbeUrl("heartbeats")
	queryParams := url.Values{}
	queryParams.Add(utils.WITBE_TOKEN_KEY, token)

	urlWithToken := utils.AddQueryParamToUrl(heartbeatUrl, queryParams)

	response, err := http.Post(urlWithToken, "application/json", nil)
	if err != nil {
		errorsHandler.HttpRequestError("Heatbeat Witbe", err)
	}
	defer response.Body.Close()
}

func getAuthBody() *bytes.Buffer {
	email := config.WITBE_EMAIL
	password := config.WITBE_PASSWORD

	if email == "" {
		errorsHandler.EnvNotSetError("WITBE_EMAIL")
	}

	if password == "" {
		errorsHandler.EnvNotSetError("WITBE_PASSWORD")
	}

	adminIdentifiant := witbeIdentifiant{
		Email:    email,
		Password: password,
	}

	authJson, err := json.Marshal(witbeAuthBody{
		AdminUser: adminIdentifiant,
	})

	if err != nil {
		errorsHandler.JsonMarshalError("authentification witbe body", err)
	}

	return bytes.NewBuffer(authJson)
}
