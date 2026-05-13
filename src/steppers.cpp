#include "steppers.hpp"
#include <stdio.h>
#include "pico/stdlib.h"
#include "hardware/pwm.h"
#include "hardware/clocks.h"
#include <cmath>


#define DEG_PER_STEP 1.8 // deg

#define WHEEL_DIAMETER 52.2 // mm
#define STEP_PER_REV 1600 // 8 microstep et 200 step pour faire un tour

steppers::steppers(int step_pin, int dir_pin, int en_pin, int ms1_pin, int ms2_pin, int chan){
    this->step_pin = step_pin;
    this->dir_pin = dir_pin;
    this->en_pin = en_pin;
    this->ms1_pin = ms1_pin;
    this->ms2_pin = ms2_pin;


    gpio_init(this->dir_pin);
    gpio_init(this->step_pin);
    gpio_init(this->ms1_pin);
    gpio_init(this->ms2_pin);
    gpio_init(this->en_pin);

    gpio_set_dir(this->dir_pin, GPIO_OUT);
    gpio_set_dir(this->step_pin,GPIO_OUT);
    gpio_set_dir(this->ms1_pin, GPIO_OUT);
    gpio_set_dir(this->ms2_pin, GPIO_OUT);
    gpio_set_dir(this->en_pin,GPIO_OUT);

    gpio_put(this->en_pin, 0);
    gpio_put(this->dir_pin, 0);
    gpio_put(this->step_pin, 1);
    gpio_put(this->ms1_pin, 0);
    gpio_put(this->ms2_pin, 0);
    this->duty_cycle = 0.5;
    float freq = 23e3;
    float div = (float)clock_get_hz(clk_sys) / (freq*1024);
    gpio_set_function(this->step_pin, GPIO_FUNC_PWM);
    pwm_set_wrap(pwm_gpio_to_slice_num(this->step_pin), 1024);
    pwm_set_clkdiv(pwm_gpio_to_slice_num(this->step_pin), div);


}

void steppers::set_dir(int dir){
        gpio_put(this->dir_pin, dir); // 0 avancer, 1 reculer
    }


void steppers::setSpeedFreq(float new_freq){ // max_freq = 6MHz
    this->freq = new_freq;
    float div = (float)clock_get_hz(clk_sys) / (this->freq * 1024.);
    uint pwm_slice = pwm_gpio_to_slice_num(this->step_pin);
    pwm_set_clkdiv(pwm_gpio_to_slice_num(this->step_pin), div);
    pwm_set_chan_level(pwm_slice, this->chan, duty_cycle*1024.);
    pwm_set_enabled(pwm_slice, true);
}

void steppers::setSpeed(float speed){
    setSpeedFreq(convertSpeedToFreq(speed));
}

// void steppers::move(){
//     gpio_put(this->step_pin, 0);
//     sleep_us(500);
//     gpio_put(this->step_pin, 1);
//     sleep_us(500);
// }


void steppers::process(){

    gpio_put(this->step_pin, 0);
    busy_wait_us(5);
    gpio_put(this->step_pin,1);
    busy_wait_us(5);
    
}

// void steppers::stop(){

// }
float getSpeed_mm_per_s(float freq){
    float mm_per_sec_speed = (float)freq/STEP_PER_REV * M_PI * WHEEL_DIAMETER;
    return mm_per_sec_speed;
}

float convertSpeedToFreq(float speed){
    return speed/(M_PI*WHEEL_DIAMETER) * STEP_PER_REV;
}