package errorsHandler

import (
	"fmt"
	"os"
	"reflect"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func EnvNotSetError(envKey string) {
	logWithExitCode(fmt.Sprintf("Vous devez ajouter une variable d'environnement pour : %v", envKey))
}

func HttpRequestError(requeteName string, err error) {
	logWithExitCode(fmt.Sprintf("Une erreur est apparu pour la requête : %s (%v)", requeteName, err))
}

func HttpResponseError(errMessage string) {
	logWithExitCode(errMessage)
}

func HttpReadBodyError[T any](bodyType T, err error) {
	logWithExitCode(fmt.Sprintf("Impossible de récupérer le corp de la requête : %s (%v)", reflect.TypeOf(bodyType).Name(), err))
}

func HttpForbiddenError(errorResponse error, requestName string) {
	logWithExitCode(fmt.Sprintf("%s : Vous n'avez pas les droits pour consulter cette ressource (403 : Forbidden)", requestName))
}

func HttpUnauthoriseError(errorResponse error, resquestName string) {
	logWithExitCode(fmt.Sprintf("%s : Vous n'êtes pas authorisé a consulté cette ressource (401 : Unauthorized)", resquestName))
}

func HttpConvertResponseError(requestName string, err error) {
	logWithExitCode(fmt.Sprintf("Impossible de désérialisé la réponse pour la requete : %s (%v)", requestName, err))
}

func JsonMarshalError(dataType string, err error) {
	logWithExitCode(fmt.Sprintf("Impossible de convertir en json : %s (%s)", dataType, err))
}

func logWithExitCode(errorMessage string) {
	fmt.Printf("%s: %s ", enum.CRITICAL.String(), errorMessage)
	os.Exit(enum.CRITICAL.Code())
}
