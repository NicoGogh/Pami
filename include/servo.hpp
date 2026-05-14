class servo{

    int pwm_pin;
    
    int chan;
    int freq;
    float duty_cycle;
    public:
    void do_things();
    servo(int pwm_pin);
 
};