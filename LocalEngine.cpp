#include "LocalEngine.h"
#include "llama.h"
#include <memory>
#include <atomic>
#include <algorithm>
#include <vector>
#include <cstring>
#include <mutex>
#include <string>
#if __APPLE__
#include <TargetConditionals.h>
#endif

namespace {
struct Progress {
    void *user;
    sosy_progress call;
    int32_t stage=0, value=0;
    std::atomic<bool> cancelled{false};
    bool tick(int32_t s,int32_t v) {
        stage=s;value=v;
        if (call && !cancelled) cancelled=call(user,stage,value)==0;
        return !cancelled;
    }
};
bool loadProgress(float x,void *data) {
    return static_cast<Progress*>(data)->tick(0, int32_t(100*x));
}
bool stop(void *data) {
    auto p=static_cast<Progress*>(data);
    return p->cancelled.load(std::memory_order_relaxed);
}
void quiet(ggml_log_level,const char *,void *) {}
std::once_flag started;
std::mutex inference;
}
extern "C" int32_t sosy_generate(const char *model,const char *prompt,const char *grammar,int32_t gpu,
                                int32_t threads,int32_t limit,char *output,int32_t capacity,
                                void *observer,sosy_progress progress) {
    if (!model || !prompt || !grammar || !output || capacity<2 || limit<1 || limit>1536) return -1;
    output[0]=0;
    std::unique_lock<std::mutex> lock(inference,std::try_to_lock);
    if(!lock.owns_lock())return -9;
    Progress state{observer,progress};
    try {
        std::call_once(started,[]{
            llama_log_set(quiet,nullptr);
#if !__APPLE__
            ggml_backend_load_all();
#endif
            llama_backend_init();
        });
        if(!state.tick(0,0))return -8;
        auto mp=llama_model_default_params();
#if __APPLE__ && !TARGET_OS_SIMULATOR
        mp.n_gpu_layers=gpu ? 99:0;
#else
        (void)gpu;mp.n_gpu_layers=0;
#endif
        mp.progress_callback=loadProgress;
        mp.progress_callback_user_data=&state;
        using Model=std::unique_ptr<llama_model,decltype(&llama_model_free)>;
        Model network(llama_model_load_from_file(model,mp),llama_model_free);
        if(!network)return state.cancelled ? -8:-2;
        const auto vocab=llama_model_get_vocab(network.get());
        if(!vocab)return -2;
        std::vector<llama_token> tokens(4096);
        const int size=llama_tokenize(vocab,prompt,int32_t(std::strlen(prompt)),tokens.data(),4096,false,true);
        if(size<=0 || size+limit+2>4096)return -3;
        auto cp=llama_context_default_params();
        cp.n_ctx=uint32_t((size+limit+257)/256*256);
        cp.n_batch=256;cp.n_ubatch=128;
        cp.n_threads=cp.n_threads_batch=std::max(1,std::min(int(threads),6));
        cp.abort_callback=stop;cp.abort_callback_data=&state;
        using Context=std::unique_ptr<llama_context,decltype(&llama_free)>;
        Context ctx(llama_init_from_model(network.get(),cp),llama_free);
        if(!ctx)return -4;
        using Sampler=std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)>;
        Sampler chain(llama_sampler_chain_init(llama_sampler_chain_default_params()),llama_sampler_free);
        if(!chain)return -5;
        auto syntax=llama_sampler_init_grammar(vocab,grammar,"root");
        if(!syntax)return -5;
        llama_sampler_chain_add(chain.get(),syntax);
        llama_sampler_chain_add(chain.get(),llama_sampler_init_greedy());
        for(int cursor=0;cursor<size;){
            if(!state.tick(1,100*cursor/size))return -8;
            int count=std::min(256,size-cursor);
            if(llama_decode(ctx.get(),llama_batch_get_one(tokens.data()+cursor,count)))return state.cancelled ? -8:-6;
            cursor+=count;
        }
        int total=0;
        for(int i=0;i<limit;i++){
            if(!state.tick(2,i))return -8;
            llama_token token=llama_sampler_sample(chain.get(),ctx.get(),-1);
            if(token<0 || llama_vocab_is_eog(vocab,token))return total>0 ? total:-7;
            char piece[512];
            int n=llama_token_to_piece(vocab,token,piece,sizeof(piece),0,false);
            if(n<0 || n>=capacity-total)return -7;
            std::memcpy(output+total,piece,size_t(n));total+=n;output[total]=0;
            if(llama_decode(ctx.get(),llama_batch_get_one(&token,1)))return state.cancelled ? -8:-6;
        }
        return -7;
    }catch(...){return state.cancelled ? -8:-10;}
}
