#!/usr/bin/php
<?php

// Chemin du fichier de log temporaire
$log_file = '/tmp/debug-notif-otrs.log';

putenv('https_proxy=http://srv-proxy.intranet.opt:3128');
putenv('no_proxy=localhost,localhost4,127.0.0.1,intranet.opt,dmz.opt');

function checkOptions($opts) {
    if (!count($opts) || isset($opts["help"])) {
        printHelp();
    }
    if (!validOption($opts, "contactemail") || !validOption($opts, "contactname") || !validOption($opts, "hostname")
        || !validOption($opts, "hostaddress") || !validOption($opts, "centengine-cmd")
        || !validOption($opts, "otrsnotif") || !validOption($opts, "state")) {
        print "Options --contactemail, --contactname, --hostname, --hostaddress,".
            "--state, --centengine-cmd, --otrsnotif are required.\n";
        printHelp();
    }
    if (validOption($opts, "servicedesc") && !validOption($opts, "serviceoutput")) {
        print "Option --serviceoutput is required for service notification.\n";
        printHelp();
    }
    if (!is_writable($opts["centengine-cmd"])) {
        print "Centengine command file (--centengine-cmd) is not writable.\n";
        printHelp();
    }
    return $opts;
}

function validOption($opts, $key) {
    return isset($opts[$key]) && $opts[$key] != "";
}

function printHelp() {
    print "Command usage help :\n";
    print "--contactemail    (required) notifying contact email address (\$CONTACTEMAIL\$)\n";
    print "--contactname     (required) notifying contact name (\$CONTACTNAME\$)\n";
    print "--hostname        (required) host name (\$HOSTNAME\$)\n";
    print "--hostaddress     (required) host address (\$HOSTADDRESS\$)\n";
    print "--state           (required) host or service state depending on notification type (\$HOSTSTATE\$ OR \$SERVICESTATE\$)\n";
    print "--centengine-cmd  (required) centengine command file path (ex: /var/lib/centengine/rw/centengine.cmd)\n";
    print "--otrsnotif       (required) OTRS support group (\$_HOSTOTRSNOTIF\$)\n";
    print "--servicedesc     (required for service notification) service description (\$SERVICEDESC\$)\n";
    print "--serviceoutput   (required for service notification) service information (\$SERVICEOUTPUT\$)\n";
    print "--verbose         (optional) enable debug mode\n";
    exit(3);
}

function writeLog($opts, $message) {
    print "[".date('Y-m-d H:i:s')."] [contact:".$opts['contactemail']."]".
    " [host:".$opts['hostname']."]".
    (isset($opts['servicedesc']) ? " [service:".$opts['servicedesc']."]" : '').
    " [state:".$opts['state']."]".
    " [otrsnotif:".$opts['otrsnotif']."]".
    " ".$message."\n";
    exit(2);
}

function getQueueID($otrsnotif) {
    switch ($otrsnotif) {
        case 'Notif-AS400':
            return 191;  // DSI::Support N2::SEP-AS400
        case 'Notif-Reseaux':
            return 193;  // DSI::Support N2::SEP-Reseaux
        case 'Notif-Unix':
            return 194;  // DSI::Support N2::SEP-Unix
        case 'Notif-Windows':
            return 195;  // DSI::Support N2::SEP-Windows
        default:
            return null;  // Return null if no valid OTRSNOTIF value is found
    }
}

function checkOTRSTicket($hostname, $servicedesc, $otrsnotif) {
    // Prepare the OTRS API URL
    $url = 'https://opt-nc.managed-otrs.com/otrs/nph-genericinterface.pl/Webservice/GenericTicketConnectorREST/TicketSearch';

    logMessage("Construction du payload à envoyer à l'API ");

    // Prepare the payload
    $payload = json_encode([
        'UserLogin' => 'WS_OTRS',
        'Password' => 'WSOTRS2015',
        'QueueIDs' => getQueueID($otrsnotif),  // Fetch the correct Queue ID based on OTRSNOTIF value
        'StateType' => 'open',
        //'Title' => "TEST"
        'Title' => "$hostname/$servicedesc*"
    ]);

    logMessage("Sending request to OTRS API with payload: " . $payload);

    // DEBUG
    //$curl_log = '/tmp/curl_debug.log';
    //$fp = fopen($curl_log, 'a+');  // Ouvrir le fichier en mode ajout

    //if (!$fp) {
    //    logMessage("Erreur : Impossible d'ouvrir le fichier de log cURL pour écriture.");
    //} else {
    //    logMessage("Le fichier de log cURL a été ouvert avec succès.");
    //}

    // Use CURL to send a POST request
    $ch = curl_init($url);
    curl_setopt($ch, CURLOPT_POST, 1);
    curl_setopt($ch, CURLOPT_POSTFIELDS, $payload);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, ['Content-Type: application/json']);


    // Activer les logs cURL
    //curl_setopt($ch, CURLOPT_VERBOSE, true);
    //curl_setopt($ch, CURLOPT_STDERR, $fp);  // Rediriger les logs cURL vers le fichier

    logMessage("Envoi de la requête à l'API OTRS.");
    
    $response = curl_exec($ch);  

    //DEBUG Pour tests
    //$response = '{"TicketID": [12345]}';  // Simulate a successful response


    // **Ajoutez la gestion des erreurs cURL ici** :
    //if (curl_errno($ch)) {
        // Si une erreur cURL survient, loggez l'erreur
        //logMessage("Erreur cURL : " . curl_error($ch));
    //} else {
        // Si la requête a réussi, loggez le succès
        //logMessage("Réponse API OTRS reçue avec succès : " . $response);
    //}

    // Fermeture de la connexion cURL
    curl_close($ch);
    
    //fclose($fp);

    logMessage("Received response from OTRS API: " . $response);

    // Decode the API response
    $result = json_decode($response, true);

    // Check if a ticket ID was returned
    if (!empty($result['TicketID'])) {
        logMessage("OTRS ticket found: " . $result['TicketID'][0]);
        return $result['TicketID'][0];  // Return the first found ticket ID
    } else {
        logMessage("No OTRS ticket found.");
        return null;  // No open ticket found
    }
}

function logMessage($message) {
    global $verbose;
    global $log_file;
    if ($verbose) {
        print "[" . date('Y-m-d H:i:s') . "] DEBUG: " . $message . "\n";
        // Écriture dans le fichier de log
        file_put_contents($log_file, "[" . date('Y-m-d H:i:s') . "] DEBUG: " .$message."\n", FILE_APPEND);
    }
}

$longOpts = array(
    "help",
    "contactemail:",
    "contactname:",
    "hostname:",
    "hostaddress:",
    "servicedesc:",
    "state:",
    "serviceoutput:",
    "centengine-cmd:",
    "otrsnotif:",
    "verbose",   // Ajout de l'option verbose
    "debug"      // Ajout de l'option debug comme alternative
);
$options = checkOptions(getopt('', $longOpts));

// Variable globale pour savoir si on est en mode verbose ou debug
$verbose = isset($options['verbose']) || isset($options['debug']);

logMessage("Début script de notif");

// Modify the main logic to check for an existing ticket before creating a new one
$ticketID = checkOTRSTicket($options['hostname'], $options['servicedesc'], $options['otrsnotif']);

if ($ticketID) {
    // If an existing ticket is found, acknowledge in Centreon and add a comment with the ticket ID
    $cmd = "[".time()."] ACKNOWLEDGE_SVC_PROBLEM;".$options['hostname'].";".$options['servicedesc'].";1;0;1;".$options['contactname'].";Ticket found: ".$ticketID."\n";
    $cmd = "/usr/bin/printf \"".$cmd."\" >> ".$options['centengine-cmd'];
    exec($cmd, $returnCode, $message);
    logMessage("Acknowledge command executed: $cmd");
} else {
    logMessage("No ticket found, proceeding with notification email.");
    // No existing ticket, proceed with the normal email and ticket creation process
    // Original logic to send an email and create a ticket will go here
    // Manually build JSON for URL with `$` after hostname
    $hostname = urlencode($options['hostname']) . '$'; // Append `$` to the encoded hostname
    $filter = '{"criterias":[{"name":"search","value":"'.$hostname.'"}]}';
    $encodedFilter = urlencode($filter);
    $url = "https://centreon.intranet.opt/centreon/monitoring/resources?filter=$encodedFilter";

    // Subject and body content
    $subject = $options['hostname']." injoignable";
    if (isset($options['servicedesc'])) {
        $subject = $options['hostname']. "/".$options['servicedesc']." - ".substr($options['serviceoutput'], 0, 50);
    }

    $body = array(
        "URL Centreon : $url",
        "Equipement concerné : ".$options['hostname'],
        "IP de l'équipement : ".$options['hostaddress'],
        "Statut : ".$options['state'],
        "File OTRS : ".$options['otrsnotif']
    );

    if (isset($options['serviceoutput'])) {
        $body[] = "Service concerné : ".$options['servicedesc'];
        $body[] = "Informations : ".$options['serviceoutput'];
    }

    // Email headers
    $headers = array(
        'MIME-Version: 1.0',
        'Content-type: text/plain; charset=UTF-8'
    );

    // Send email
    if (mail($options['contactemail'], $subject, implode("\r\n", $body), implode("\r\n", $headers))) {
        $cmd = "[".time()."] ACKNOWLEDGE_HOST_PROBLEM;".$options['hostname'].";1;0;1;".$options['contactname'].";Auto acknowledgement after OTRS ticket creation\n";
        if (isset($options['servicedesc'])) {
            $cmd = "[".time()."] ACKNOWLEDGE_SVC_PROBLEM;".$options['hostname'].";".$options['servicedesc'].";1;0;1;".$options['contactname'].";Auto acknowledgement after OTRS ticket creation\n";
        }
        $cmd = "/usr/bin/printf \"".$cmd."\" >> ".$options['centengine-cmd'];
        exec($cmd, $returnCode, $message);
        if ($message) {
            print "[".date('Y-m-d H:i:s')."] [contact:".$options['contactemail']."]".
                " [host:".$options['hostname']."]".
                (isset($options['servicedesc']) ? " [service:".$options['servicedesc']."]" : '').
                " [state:".$options['state']."]".
                " [otrsnotif:".$options['otrsnotif']."]".
                " Error while writing to centengine command file.\n";
                writeLog($options, "Error while sending ACK command : ".$message.". Command:".$cmd);
            exit(2);
        }
    } else {
        writeLog($options, "Error while sending email");
        exit(2);    
    }
}
