#pragma once
#include "pami.hpp"
#include "speed_profile.hpp"
#include "steppers.hpp"



class controller{
    pami *pamis;
    speed_profile *speed_profile_dist;
    speed_profile *speed_profile_angle;
    float dt;
    float angle;
    public:
    bool isIdle();

    controller(pami *pamis, speed_profile *speed_profile_dist, speed_profile *speed_profile_angle, float dt);
    void process();
};