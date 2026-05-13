#pragma once
class speed_profile{

    float time;
    float Ta;
    float Tc;
    float Td;
    float aMax;
    float vMax;
    float direction; 
    float target;   
    float dt;
    float position;
    float speed;
    bool done;
    bool trapeze;

    public:
    speed_profile(float aMax, float vMax, float dt);
    float process();
    void init_trajectory(float distance);
    float getSpeed();
    bool isDone();
    int getDirection(); 


};