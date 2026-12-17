<?php
declare(strict_types=1);

$started = microtime(true);
$hostname = getenv('DEMO_VHOST');
sleep(random_int(1, 4));

header('Content-Type: text/plain; charset=UTF-8');
printf("Virtual host: %s\nExecution time: %.3f s\n", $hostname, microtime(true) - $started);
