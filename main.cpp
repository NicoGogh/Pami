#include <stdio.h>
#include "pico/stdlib.h"
#include "steppers.hpp"
#include "speed_profile.hpp"
#include "pami.hpp"
#include "controller.hpp"
#include "hardware/timer.h"
#include "servo.hpp"
#define BUF_SIZE 64
static char buf[BUF_SIZE];
static int  buf_pos = 0;

bool yellowTeam = true;
int pami_number = 1;

controller *g_controller = nullptr;

bool timer_callback(repeating_timer_t *rt){
    if (g_controller) g_controller->process();
    return true;
}

bool read_command(char *cmd, float *value){
    int c = stdio_getchar_timeout_us(0);
    if (c == PICO_ERROR_TIMEOUT) return false;
    if (c == '\n' || c == '\r'){
        if (buf_pos == 0) return false;
        buf[buf_pos] = '\0';
        buf_pos = 0;
        char type[2] = {0};
        float val = 0;
        if (sscanf(buf, "%1s %f", type, &val) == 2){
            *cmd = type[0];
            *value = val;
            return true;
        }
        return false;
    }
    if (buf_pos < BUF_SIZE - 1)
        buf[buf_pos++] = (char)c;
    return false;
}
struct waypoint {
char type;    // 'd' ou 'a'
float value;  // mm ou radians
};

const waypoint mission[] = {
            {'d', 300.0f},       // avancer 200mm
            {'a', -1.5708f},      // tourner 90° à gauche
            {'d', 800.0f},       // avancer 300mm

            };  
const int mission_size = sizeof(mission) / sizeof(mission[0]);
int current_waypoint = 0;

int main() {
    stdio_init_all();
    sleep_ms(2000);
    // printf("START\n");
    int tirette_pin = 15;
    steppers lStepper(1, 0, 4, 2, 3, 1);
    steppers rStepper(9, 8, 12, 11, 10, 1);
    // printf("steppers OK\n");

    float dt = 0.005f;
    speed_profile sp_dist(200, 500, dt);
    speed_profile sp_angle(1,2, dt);
    // printf("speed profiles OK\n");
    servo servomot(28);

    pami pamis(&rStepper, &lStepper);
    controller Controller(&pamis, &sp_dist, &sp_angle, dt);
    g_controller = &Controller;
    // printf("controller OK\n");

    repeating_timer_t timer;
    add_repeating_timer_us(-5000, timer_callback, nullptr, &timer);
    // printf("timer OK\n");

    gpio_init(tirette_pin);
    gpio_set_dir(tirette_pin, GPIO_IN);
    gpio_pull_down(tirette_pin);
    if (yellowTeam){
        if (pami_number == 1){
        const waypoint mission[] = {
            {'d', 300.0f},       // avancer 200mm
            {'a', -1.5708f},      // tourner 90° à gauche
            {'d', 800.0f},       // avancer 300mm

            };  
        
        }
        else if (pami_number == 2){
            const waypoint mission[] = {
            {'d', 420.0f},       // avancer 200mm
            {'a', -1.5708f},      // tourner 90° à gauche
            {'d', 750.0f},       // avancer 300mm


            };  
        }
        else if (pami_number == 3){
            const waypoint mission[] = {
            {'d', 550.0f},       // avancer 200mm
            {'a', -1.5708f},      // tourner 90° à gauche
            {'d', 700.0f},       // avancer 300mm

            };  
        }
        // else if (pami_number == 4){

        // }
    }
    else{
        if (pami_number == 1){
        const waypoint mission[] = {
            {'d', 300.0f},       // avancer 200mm
            {'a', 1.5708f},      // tourner 90° à gauche
            {'d', 800.0f},       // avancer 300mm

            };  
        
        }
        else if (pami_number == 2){
            const waypoint mission[] = {
            {'d', 420.0f},       // avancer 200mm
            {'a', 1.5708f},      // tourner 90° à gauche
            {'d', 750.0f},       // avancer 300mm


            };  
        }
        else if (pami_number == 3){
            const waypoint mission[] = {
            {'d', 550.0f},       // avancer 200mm
            {'a', 1.5708f},      // tourner 90° à gauche
            {'d', 700.0f},       // avancer 300mm

            };  
        }
    }

 while(true){
    if(gpio_get(tirette_pin) == 0){
        // Lancer le prochain waypoint dès que le robot est idle
        if (Controller.isIdle() && current_waypoint < mission_size){
            waypoint wp = mission[current_waypoint];

            if (wp.type == 'd'){
                printf("Waypoint %d : avancer %.1f mm\n", current_waypoint, wp.value);
                sp_dist.init_trajectory(wp.value);
            }
            else if (wp.type == 'a'){
                printf("Waypoint %d : tourner %.4f rad\n", current_waypoint, wp.value);
                sp_angle.init_trajectory(wp.value);
            }
            current_waypoint++;
        }

        if (current_waypoint >= mission_size && Controller.isIdle()){
            printf("Mission terminée !\n");
            sleep_ms(200); // attendre avant de recommencer
            current_waypoint = 0; // recommencer la mission
            servomot.do_things();
        }

        tight_loop_contents();
    }
    }
}



// while(true){
//     // Lancer le prochain waypoint dès que le robot est idle
//     if (Controller.isIdle() && current_waypoint < mission_size){
//         waypoint wp = mission[current_waypoint];

//         if (wp.type == 'd'){
//             printf("Waypoint %d : avancer %.1f mm\n", current_waypoint, wp.value);
//             speed_profile_distance.init_trajectory(wp.value);
//         }
//         else if (wp.type == 'a'){
//             printf("Waypoint %d : tourner %.4f rad\n", current_waypoint, wp.value);
//             speed_profile_angle.init_trajectory(wp.value);
//         }
//         current_waypoint++;
//     }

//     if (current_waypoint >= mission_size && Controller.isIdle()){
//         printf("Mission terminée !\n");
//         sleep_ms(5000); // attendre avant de recommencer
//         current_waypoint = 0; // recommencer la mission
//     }

//     tight_loop_contents();
// }

// if (Controller.isIdle() && current_waypoint < mission_size){
//     sleep_ms(200); 
//
// }


