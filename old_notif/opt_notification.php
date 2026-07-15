#!/opt/rh/rh-php73/root/usr/bin/php
####!/usr/bin/php
<?php

class Argument {

    public $label;
    public $mandatory;
    public $longOpt;
    public $centreonArg;
    public $dependency;
    protected $value = null;

    function __construct($label, $mandatory, $longOpt, $centreonArg = null, $dependency = null) {
        $this->label = $label;
        $this->mandatory = $mandatory;
        $this->longOpt = $longOpt;
        $this->centreonArg = $centreonArg;
        $this->dependency = $dependency;
    }

    public function setValue($value) {
        $this->value = $value;
    }

    public function getValue() {
        return $this->value;
    }
}

class NotificationTypeArgument extends Argument {

    protected $notificationTypes = [
        "PROBLEM" => ["translation" => "INCIDENT", "color" => null],
        "RECOVERY" => ["translation" => "RETABLISSEMENT", "color" => null],
        "ACKNOWLEDGEMENT" => ["translation" => "ACQUITTEMENT", "color" => "#fefc8d"],
        "FLAPPINGSTART" => ["translation" => "DEBUT BAGOT", "color" => "#4285f4"],
        "FLAPPINGSTOP" => ["translation" => "FIN BAGOT", "color" => "#4285f4"],
        "FLAPPINGDISABLED" => ["translation" => "BAGOT DESACTIVE", "color" => "#4285f4"],
        "DOWNTIMESTART" => ["translation" => "DEBUT MAINTENANCE", "color" => "#ea9999"],
        "DOWNTIMEEND" => ["translation" => "FIN MAINTENANCE", "color" => "#ea9999"],
        "DOWNTIMECANCELLED" => ["translation" => "MAINTENANCE ANNULEE", "color" => "#ea9999"],
    ];
    protected $rawValue = null;
    protected $color = null;

    function __construct($label, $mandatory, $longOpt, $centreonArg = null, $dependency = null) {
        parent::__construct($label, $mandatory, $longOpt, $centreonArg, $dependency);
    }

    public function setValue($value) {
        $this->color = (isset($this->notificationTypes[$value]) ? $this->notificationTypes[$value]["color"] : "N/A");
        $this->value = (isset($this->notificationTypes[$value]) ? $this->notificationTypes[$value]["translation"] : "N/A");
        $this->rawValue = $value;
    }

    public function getColor() {
        return $this->color;
    }
    public function getRawValue() {
        return $this->rawValue;
    }
    public function setColor($color) {
        $this->color = $color;
    }
}

class HostStateArgument extends Argument {

    protected $states = [
        "UP" => ["translation" => "DISPONIBLE", "color" => "#87bd24"],
        "DOWN" => ["translation" => "INDISPONIBLE", "color" => "#ed1c25"],
        "UNREACHABLE" => ["translation" => "INJOIGNABLE", "color" => "#818185"],
        "PENDING" => ["translation" => "EN ATTENTE", "color" => "#2ad1d4"]
    ];
    protected $color = null;

    function __construct($label, $mandatory, $longOpt, $centreonArg = null, $dependency = null) {
        parent::__construct($label, $mandatory, $longOpt,$centreonArg, $dependency);
    }

    public function setValue($value) {
        $this->value = (isset($this->states[$value]) ? $this->states[$value]["translation"] : "N/A");
        $this->color = (isset($this->states[$value]) ? $this->states[$value]["color"] : "#818185");
    }

    public function getColor() {
        return $this->color;
    }
}

class HostArgument extends Argument {

    function __construct($label, $mandatory, $longOpt, $centreonArg = null, $dependency = null) {
        parent::__construct($label, $mandatory, $longOpt,$centreonArg, $dependency);
    }

    public function setValue($value) {
        $this->value = strtoupper($value);
    }
}

class ServiceStateArgument extends Argument {

    protected $states = [
        "OK" => ["translation" => "OK", "color" => "#87bd24"],
        "WARNING" => ["translation" => "ALERTE", "color" => "#fda125"],
        "CRITICAL" => ["translation" => "CRITIQUE", "color" => "#ed1c25"],
        "UNKNOWN" => ["translation" => "INCONNU", "color" => "#818185"],
        "PENDING" => ["translation" => "EN ATTENTE", "color" => "#2ad1d4"]
    ];
    protected $color = null;

    function __construct($label, $mandatory, $longOpt, $centreonArg = null, $dependency = null) {
        parent::__construct($label, $mandatory, $longOpt,$centreonArg, $dependency);
    }

    public function setValue($value) {
        $this->value = (isset($this->states[$value]) ? $this->states[$value]["translation"] : "N/A");
        $this->color = (isset($this->states[$value]) ? $this->states[$value]["color"] : "#818185");
    }

    public function getColor() {
        return $this->color;
    }
}

function exitWithStateArgumentError($list) {
    print "One (and only one) of these two option is required :\n";
    print formatHelpLine($list["host-state"]) . "\n";
    print formatHelpLine($list["service-state"]) . "\n";
    exit(3);
}

function checkOptions ($opts, $list) {
    if (!count($opts) || isset($opts["help"])) {
        printHelp($list);
    }
    if (isset($opts["service"]) && !isset($opts["service-state"])) {
        print "The following option is required for service notification: \n";
        print formatHelpLine($list["service-state"]) . "\n";
        exit(3);
    } else if (!isset($opts["service"]) && !isset($opts["host-state"])) {
        print "The following option is required for host notification: \n";
        print formatHelpLine($list["host-state"]) . "\n";
        exit(3);
    }
    if ((!isset($opts["host-state"]) && !isset($opts["service-state"]))
        || (isset($opts["host-state"]) && isset($opts["service-state"]))) {
       exitWithStateArgumentError($list);
    }
    $errors = array();
    foreach($list as $name => $obj) {
        if ($obj->mandatory && !isset($opts[$name])) {
            array_push($errors, formatHelpLine($obj));
        } else if (isset($opts[$name]) && is_array($opts[$name])) {
            print "Each command line option must be specified only once\n";
            exit(3);
        } else if (isset($opts[$name])) {
            $obj->setValue($opts[$name]);
        }
    }
    if (count($errors)) {
        print "Missing following arguments :\n";
        foreach ($errors as $err) {
            print "    " . $err . "\n";
        }
        exit(3);
    }
    return $list;
}

function printHelp ($list) {
    print "Command usage help :\n";
    foreach ($list as $name => $obj) {
        print "    " . formatHelpLine($obj) . "\n";
    }
    exit(3);
}

function formatHelpLine ($obj) {
    $line =  "--".
            str_replace(":", "", $obj->longOpt) .
            " " . ($obj->centreonArg ? $obj->centreonArg . " ": "").": " ;
    if ($obj->dependency) {
        $line .= "(mandatory if ".$obj->dependency.")";
    } else {
        $line .= ($obj->mandatory ? "(mandatory)" : "(optionnal) ");
    }
    $line .= " ".$obj->label . ".";
    return $line;
}

function getSummary ($notificationType, $host, $service, $state, $contactName = null) {
    $summary = "N/A";
    $emailSubject = "N/A";
    if ($notificationType->getRawValue() == "PROBLEM" || $notificationType->getRawValue() == "RECOVERY") {
        $emailSubject = $state . " - ". $host;
        $summary = "L'hôte " . $host . " est dans l’état ".$state;
        if (!is_null($service)) {
            $emailSubject .= " - " . $service;
            $summary = "Le service " . $service . " de l'hôte " . $host . " est dans l’état " . $state;
        }
    } else if (preg_match("/FLAPPING/", $notificationType->getRawValue())) {
        $emailSubject = $notificationType->getValue() . " - ". $host;
        $summary = "L'hôte " . $host . " est dans l’état ".$state;
        if ($notificationType->getRawValue() == "FLAPPINGSTART") {
            $summary = "L'hôte " . $host ." est bagottant";
        } else if ($notificationType->getRawValue() == "FLAPPINGSTOP") {
            $summary = "L'hôte " . $host . " n'est plus bagottant";
        } else {
            $summary = "Bagot désactivé sur l'hôte ".$host;
        }
        if (!is_null($service)) {
            $emailSubject .= " - ".$service;
             $summary = strtolower($summary);
            if ($notificationType->getRawValue() == "FLAPPINGSTART") {
                $summary = "Le service " . $service . " de l'hôte " . $host. " est bagottant";
            } else if ($notificationType->getRawValue() == "FLAPPINGSTOP") {
                $summary = "Le service " . $service . " de l'hôte " . $host. " n'est plus bagottant";
            } else {
                $summary = "Bagot désactivé sur le service " . $service . " de l'hôte ".$host;
            }
        }
    } else if (preg_match("/DOWNTIME/", $notificationType->getRawValue())) {
        $emailSubject = $notificationType->getValue() . " - ". $host;
        $summary = "La plage de maintenance";
        if (!is_null($service)) {
            $emailSubject .= " - ".$service;
            $summary .= " du service ".$service;
        }
        $summary .= " de l'hôte " . $host . " est ";
        if ($notificationType->getRawValue() == "DOWNTIMESTART") {
            $summary .= "démarée";
        } else if ($notificationType->getRawValue() == "DOWNTIMEEND") {
            $summary .= "terminée";
        } else {
            $summary .= "annulée";
        }
    } else if ($notificationType->getRawValue() == "ACKNOWLEDGEMENT") {
        $emailSubject = $state . " - ". $host;
        $summary = "L'hôte " . $host . " a été acquitté par ".$contactName;
        if (!is_null($service)) {
            $emailSubject .= " - " . $service;
            $summary = "Le service " . $service . " de l'hôte "
            . $host . " a été acquitté par " . $contactName;
        }
        $emailSubject .= " (AQUITTE)";
    }
    return array($emailSubject, $summary);
}

function formatHtmlTemplate($html, $list) {
    foreach($list as $name => $obj) {
        if (!is_null($obj->getValue())) {
            $html = str_replace("{{" . $name . "}}", htmlentities($obj->getValue()), $html);
        }
    }
    $serviceState = $list['service-state'];
    $hostState = $list['host-state'];
    $host = $list['host-name'];
    $service = $list['service'];
    $contact = (isset($list['ack-author']) ? $list['ack-author'] : null);
    $notificationType = $list['notification-type'];
    $state = ($hostState->getValue() ? $hostState->getValue() : $serviceState->getValue());
    $color = ($hostState->getValue() ? $hostState->getColor() : $serviceState->getColor());
    $color = ($notificationType->getColor() ? $notificationType->getColor() : $color);
    $summary = getSummary($notificationType, strtoupper($host->getValue()),
                            $service->getValue(), $state, ($contact ? $contact->getValue() : null));
    $html = str_replace("{{summary}}", htmlentities($summary[1]), $html);
    $html = str_replace("{{state-color}}", $color, $html);
    $html = str_replace("{{state}}", htmlentities(ucwords($state)), $html);
    if ($service->getValue()) {
        $html = str_replace("<!-- service", "", $html);
        $html = str_replace("service-->", "", $html);
    }
    if ($notificationType->getRawValue() == 'ACKNOWLEDGEMENT') {
        $html = str_replace("<!-- ack", "", $html);
        $html = str_replace("ack-->", "", $html);
    }
    return [$summary[0], $html];
}

$optionList = [
    "help" => new Argument("print this output", false, "help"),
    "notification-type" => new NotificationTypeArgument("requires the Centreon notification type", true, "notification-type:", "\$NOTIFICATIONTYPE\$"),
    "contact-email" => new Argument("requires the contact e-mail", true, "contact-email:", "\$CONTACTEMAIL\$"),
    "host-name" => new HostArgument("requires the host name", true, "host-name:", "\$HOSTNAME\$"),
    "host-address" => new Argument("requires the host address", true, "host-address:", "\$HOSTADDRESS\$"),
    "hostgroup" => new Argument("requires the host group alias", true, "hostgroup:", "\$HOSTGROUPNAMES\$"),
    "service" => new Argument("requires the service description if notifying for a service", false, "service:", "\$SERVICEDESC\$"),
    "host-state" => new HostStateArgument("requires the host state for host notification type", false, "host-state:", "\$HOSTSTATE\$", "host type event"),
    "service-state" => new ServiceStateArgument("requires the service state for service notification type", false, "service-state:","\$SERVICESTATE\$", "service type event"),
    "date" => new Argument("requires the notification date time", true, "date:", "\$DATE\$"),
    "output" => new Argument("requires the host or service check output", true, "output:", "\$HOSTOUTPUT\$ | \$SERVICEOUTPUT\$"),
    "ack-author" => new Argument("The contact that acknowledged the host or service state", true, "ack-author:", "\$HOSTACKAUTHOR\$ | \$SERVICEACKAUTHOR\$"),
    "ack-comment" => new Argument("The acknowledgement comment", true, "ack-comment:", "\$HOSTACKCOMMENT\$ | \$SERVICEACKCOMMENT\$"),
    "html" => new Argument("requires the html template file for the e-mail body", true, "html:", "\$USER1\$/plugins_centreon_opt/notification/notification_template.html")
];


// getting command line options and checking mandatory options
$shortOpts = "";
$longOpts = array();
foreach($optionList as $option) {
    array_push($longOpts, $option->longOpt);
}
$optionList = checkOptions(getopt($shortOpts, $longOpts), $optionList);
foreach($optionList as $key => $option) {
    print $key." - ".$option->getValue()."\n";
}
// reading html template file
$html = null;
$htmlTemplate = $optionList["html"];
if (($html = @file_get_contents($htmlTemplate->getValue())) === false) { 
    print "Cannot read html template file required to design the e-mail body\n";
    exit(3);
}
// Replacing notification event values in HTML
$email = $optionList['contact-email'];
$emailContent = formatHtmlTemplate($html, $optionList);
$headers[] = 'MIME-Version: 1.0';
$headers[] = 'Content-type: text/html; charset=iso-8859-1';
mail($email->getValue(), $emailContent[0], $emailContent[1], implode("\r\n", $headers));

