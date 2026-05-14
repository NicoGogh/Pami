#include "pami.hpp"

#define ENTRAXE 111  // mm

pami::pami(steppers *rStepper, steppers *lStepper){
    this->rStepper = rStepper;
    this->lStepper = lStepper;
}
void pami::setDirection(bool forward){ // true avancer, false reculer
        if (forward == true){
            this->rStepper->set_dir(0);
            this->lStepper->set_dir(0);
        }
        else{
            this->rStepper->set_dir(1);
            this->lStepper->set_dir(1);
        }
    }
