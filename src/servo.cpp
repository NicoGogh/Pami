#include "servo.hpp"
#include "pico/stdlib.h"
#include "stdio.h"
#include "hardware/timer.h"
#include "hardware/clocks.h"
#include "hardware/pwm.h"




servo::servo(int pwm_pin){
    this->freq = 10;
    this->chan = 0;
    this->pwm_pin = pwm_pin;
    this->duty_cycle = 0.5;
    float div = (float)clock_get_hz(clk_sys) / (freq*1024);
    gpio_init(this->pwm_pin);
    gpio_set_function(this->pwm_pin, GPIO_FUNC_PWM);
    pwm_set_wrap(pwm_gpio_to_slice_num(this->pwm_pin), 1024);
    pwm_set_clkdiv(pwm_gpio_to_slice_num(this->pwm_pin), div);

}


void servo::do_things(){
    while (true){
    for (int i = 0; i<1000; i++){
        this->freq=10;
        float div = (float)clock_get_hz(clk_sys) / (this->freq * 1024.);
        uint pwm_slice = pwm_gpio_to_slice_num(this->pwm_pin);
        pwm_set_clkdiv(pwm_gpio_to_slice_num(this->pwm_pin), div);
        pwm_set_chan_level(pwm_slice, this->chan, duty_cycle*1024.);
        pwm_set_enabled(pwm_slice, true);
        sleep_ms(1);
    }
    for (int i = 0; i < 1000;  i++){
        this->freq = 10;
        float div = (float)clock_get_hz(clk_sys) / (this->freq * 1024.);
        uint pwm_slice = pwm_gpio_to_slice_num(this->pwm_pin);
        pwm_set_clkdiv(pwm_gpio_to_slice_num(this->pwm_pin), div);
        pwm_set_chan_level(pwm_slice, this->chan, duty_cycle*1024.);
        pwm_set_enabled(pwm_slice, true);
        sleep_ms(1);
    }}




}
