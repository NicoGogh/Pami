
#pragma once
class steppers{

    int step_pin;
    int dir_pin;
    int en_pin;
    int ms1_pin;
    int ms2_pin;
    int chan;
    float freq;
    float duty_cycle;

    public:
        steppers(int step_pin, int dir_pin, int en_pin, int ms1_pin, int ms2_pin, int chan);
    
        void set_dir(int dir);
        void move();
        void set_ustep(int step);
        void process();
        void setSpeedFreq(float new_freq);
        float getSpeed_mm_per_s(float freq);
        void setSpeed(float speed);
        float convertSpeedToFreq(float speed);
};