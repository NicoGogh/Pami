#include <stdio.h>
#include "pico/stdlib.h"
#include "steppers.hpp"
#include "speed_profile.hpp"
#include "pami.hpp"
#include "controller.hpp"
#include "hardware/timer.h"


#define BUF_SIZE 64

static char buf[BUF_SIZE];
static int  buf_pos = 0;

controller *g_controller = nullptr;

bool timer_callback(repeating_timer_t *rt) {
    if (g_controller) g_controller->process();
    return true;
}

bool read_command(char *cmd, float *value){
        int c = stdio_getchar_timeout_us(0);
        if (c == PICO_ERROR_TIMEOUT){
            return false;
        }
        if (c == '\n' || c== '\r'){
            if (buf_pos == 0){
                return false;
            }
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
        
         if (buf_pos < BUF_SIZE - 1){
            buf[buf_pos++] = (char)c;
         }
         return false;
    }

int main()
{   

    stdio_init_all();

    sleep_ms(2000);
    int step_pin_1 = 1;
    int dir_pin_1 =0;
    int en_pin_1 = 4;
    int ms1_1 = 2;
    int ms1_2 = 3; 



    int step_pin_2 = 9 ;
    int dir_pin_2 = 8;
    int en_pin_2 = 12;
    int ms2_1 = 11;
    int ms2_2 = 10;

    float dt = 0.001;





    steppers lStepper(step_pin_1, dir_pin_1, en_pin_1,ms1_1, ms1_2, 1);
    steppers rStepper(step_pin_2, dir_pin_2, en_pin_2, ms2_1, ms2_2, 1);

    speed_profile speed_profile_distance(200,500,dt);
    speed_profile speed_profile_angle(3,6,dt);

    pami pamis(&rStepper, &lStepper);

    controller Controller(&pamis, &speed_profile_distance, &speed_profile_angle, dt);
    g_controller = &Controller;
    repeating_timer_t timer;
    add_repeating_timer_us(-1000, timer_callback, nullptr, &timer);


    while(true){
        char cmd;
        float value;

        if (read_command(&cmd, &value)){
            if (Controller.isIdle() == false){
                printf("commande non prise en compte car déplacement non fini\n");
            }
            else if (cmd == 'd'){
                printf("Commande bien reçue : distance de %-2f mm \n", value);
                speed_profile_distance.init_trajectory(value);

            }
            else if (cmd == 'a'){
                printf("Commande bien reçue : tourner de %-2f radians \n", value);
                speed_profile_angle.init_trajectory(value);
            }
            else{
                printf("commande inconnue\n");
            }
        }
        tight_loop_contents(); 
        sleep_ms(50);
    }


    


}
