clear; clc; close all;
yalmip('clear');
%% ================== 1) 基础参数 ==================
Nsim = 356;   
Np   = 24;        % 每次优化未来 24 h
dt_h = 1;         % 每时段 1 h

root = 25;
nb = 28;

line = [ ...
    1  2;
    2  3;
    3  4;
    4  5;
    5  6;
    6  7;
    7  8;
    8  9;
    3 10;
    10 11;
    11 12;
    12 13;
    13 14;
    14 15;
    6 16;    
    16 17;
    17 18;
    18 19;
    19 20;
    2 21;
    21 22;
    22 23;
    23 24;
    24 25;
    18 26;
    26 27;
    27 28];

nl = size(line,1);

% 来线/去线矩阵
upstream = zeros(nb,nl);
dnstream = zeros(nb,nl);

for ell = 1:nl
    f = line(ell,1);
    t = line(ell,2);
    dnstream(f,ell) = 1;
    upstream(t,ell) = 1;
end

% 网络参数
r_ab = 0.01 * ones(nl,1);
x_ab = 0.01 * ones(nl,1);

V0 = 380;
Vmin = 0 * 380;
Vmax = 5 * 380;

% 设备所在节点
PV_nodes   = [21 26];
WT_nodes   = [1 15];
DG_nodes   = [20 25];
BESS_nodes = [9 28];
H_nodes    = [15 22];
EB_nodes   = 19;

%% ================== 2) 负荷与温度基础曲线 ==================
base_totalLoad_kW = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'E2:E357')';

load_weight = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'H2:H29')';

load_weight = max(load_weight,0);

base_Tout_C = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'K2:K357')';

%% ================== 3) 负荷分级与核心负荷定义 ==================
CriticalBus_rec = [19 20 23 24 25];

RelBus_rec = [5 6 7 8 9 16 17 18 28];

NonCriticalBus_rec = [1 2 3 4 10 11 12 13 14 15 21 22 26 27];

CoreBus = CriticalBus_rec;
NonCoreBus = setdiff(1:nb, CoreBus);

w_shed_rec = ones(nb,1);
w_shed_rec(CriticalBus_rec)    = 1e7;
w_shed_rec(RelBus_rec)         = 1e4;
w_shed_rec(NonCriticalBus_rec) = 1e2;
%% ================== 4) 设备参数 ==================
% 柴油机
DG_Pmax_kW = 55;%保留5kw的备用
DG_Pmin_kW = 0;

% 储能
BESS_Pch_max_kW  = 80;
BESS_Pdis_max_kW = 80;
BESS_Emax_kWh = 150;
BESS_Emin_kWh = 20;

eta_ch  = 0.90;
eta_dis = 0.90;

% 氢系统
Pel_max_kW = 30;
Pfc_max_kW = 30;

Hmax_kWh = 1200;
Hmin_kWh = 50;

eta_el = 0.70;
eta_fc = 0.65;

% 电锅炉与室温模型
Tin0_C = 22;
Tmin_C = 16;
Tmax_C_room = 26;

EB_Pmax_kW = 120;
eta_EB = 0.95;
gamma_DG_heat = 0.45;

a_T = 0.96;
b_T = 0.02;
%% ================== 5) 滚动初始状态 ==================
E_now = zeros(nb,1);
E_now(9)  = 150;
E_now(28) = 150;

H_now = zeros(nb,1);
H_now(15) = 681.159675;
H_now(22) = 681.159675;

Tin_now = Tin0_C;
%% ================== 6) 结果记录变量 ==================
survival_time_h = 0;
tol_shed = 1e-4;
fail_info = '';
fail_k = NaN;

% 记录最后一次求解成功对应的完整未来 24 h 调度结果
lastWin = [];

% 总负荷、总供电、总失负荷
rec_Pd_total    = zeros(1,Nsim);
rec_Pserv_total = zeros(1,Nsim);
rec_Shed_total  = zeros(1,Nsim);

% 分级失负荷
rec_Shed_critical = zeros(1,Nsim);
rec_Shed_rel      = zeros(1,Nsim);
rec_Shed_non      = zeros(1,Nsim);

% 分级负荷需求
rec_Load_critical = zeros(1,Nsim);
rec_Load_rel      = zeros(1,Nsim);
rec_Load_non      = zeros(1,Nsim);

% 分级实际供电
rec_Serv_critical = zeros(1,Nsim);
rec_Serv_rel      = zeros(1,Nsim);
rec_Serv_non      = zeros(1,Nsim);

% 分级供电率
rec_Serv_rate_critical = zeros(1,Nsim);
rec_Serv_rate_rel      = zeros(1,Nsim);
rec_Serv_rate_non      = zeros(1,Nsim);

% 设备执行功率
rec_P_wt  = zeros(1,Nsim);
rec_P_pv  = zeros(1,Nsim);
rec_P_dg  = zeros(1,Nsim);
rec_P_fc  = zeros(1,Nsim);
rec_P_dis = zeros(1,Nsim);
rec_P_ch  = zeros(1,Nsim);
rec_P_el  = zeros(1,Nsim);
rec_P_EB  = zeros(1,Nsim);

% 状态轨迹
rec_E9  = zeros(1,Nsim+1);
rec_E28 = zeros(1,Nsim+1);
rec_H15 = zeros(1,Nsim+1);
rec_H22 = zeros(1,Nsim+1);
rec_Tin = zeros(1,Nsim+1);

rec_E9(1)  = E_now(9);
rec_E28(1) = E_now(28);
rec_H15(1) = H_now(15);
rec_H22(1) = H_now(22);
rec_Tin(1) = Tin_now;

opt = sdpsettings('solver','gurobi','verbose',0);

fprintf('\n====================================================\n');
fprintf('开始滚动优化：每隔 1 h 优化未来 24 h\n');

%% ================== 7) 滚动优化主循环 ==================
for k = 1:Nsim

    fprintf('\n========== 滚动时刻 k = %d h，优化未来 %d h ==========\n', k, Np);

    yalmip('clear');

    T = Np;

    %% ---------- 7.1 当前滚动窗口预测数据 ----------
    idx = k : k + Np - 1;

    totalLoad_kW = base_totalLoad_kW(idx);
    totalLoad_kW = totalLoad_kW(:).';   % 保证是 1×T 行向量

    Tout_C = base_Tout_C(idx);
    Tout_C = Tout_C(:).';               % 保证是 1×T 行向量

    Pd_kW = (load_weight(:) / sum(load_weight(:))) * totalLoad_kW;

    W_shed_mat = repmat(w_shed_rec, 1, T);
    %% ---------- 7.2 风光预测 ----------
    WT1_av_kW = zeros(1,T);
    WT2_av_kW = zeros(1,T);

    PV1_av_kW = zeros(1,T);
    PV2_av_kW = zeros(1,T);

    P_ab_max = 600 * ones(nl,T);
    Q_ab_max = 600 * ones(nl,T);

    %% ================== 8) 决策变量 ==================
    P_ab = sdpvar(nl,T,'full');
    Q_ab = sdpvar(nl,T,'full');
    V_n  = sdpvar(nb,T,'full');

    P_n = sdpvar(nb,T,'full');
    Q_n = sdpvar(nb,T,'full');

    Pd_serv = sdpvar(nb,T,'full');

    beta = sdpvar(nb,T,'full');
    P_wt = sdpvar(nb,T,'full');

    P_pv = sdpvar(nb,T,'full');

    P_dg = sdpvar(nb,T,'full');
    Q_dg = sdpvar(nb,T,'full');

    P_ch   = sdpvar(nb,T,'full');
    P_dis  = sdpvar(nb,T,'full');
    E_bess = sdpvar(nb,T+1,'full');
    u_ch   = binvar(nb,T,'full');
    u_dis  = binvar(nb,T,'full');

    Pel = sdpvar(nb,T,'full');
    Pfc = sdpvar(nb,T,'full');
    H   = sdpvar(nb,T+1,'full');
    u_el = binvar(nb,T,'full');
    u_fc = binvar(nb,T,'full');

    P_EB = sdpvar(nb,T,'full');

    Tin = sdpvar(1,T+1,'full');

    %% ================== 9) 约束 ==================
    Cons = [];

    %% ---------- 9.1 配电网约束 ----------
    for ell = 1:nl
        a = line(ell,1);
        b = line(ell,2);

        Cons = [Cons, V_n(a,:) - V_n(b,:) == ...
            (r_ab(ell)*P_ab(ell,:) + x_ab(ell)*Q_ab(ell,:)) / V0];
    end

    Cons = [Cons, P_ab(:) >= -P_ab_max(:)];
    Cons = [Cons, P_ab(:) <=  P_ab_max(:)];

    Cons = [Cons, Q_ab(:) >= -Q_ab_max(:)];
    Cons = [Cons, Q_ab(:) <=  Q_ab_max(:)];

    Cons = [Cons, V_n(:) >= Vmin];
    Cons = [Cons, V_n(:) <= Vmax];

    Cons = [Cons, V_n(root,:).' == V0];

    %% ---------- 9.2 负荷供电约束 ----------
    % 只供核心负荷，非核心负荷全部切除
    Cons = [Cons, Pd_serv(:) >= 0];
    Cons = [Cons, Pd_serv(:) <= Pd_kW(:)];

    % 核心负荷必须全部供电
    Cons = [Cons, Pd_serv(CoreBus,:) == Pd_kW(CoreBus,:)];

    % 非核心负荷直接切除
    Cons = [Cons, Pd_serv(NonCoreBus,:) == zeros(length(NonCoreBus),T)];

    %% ---------- 9.3 风机约束 ----------
    beta_wt = beta(WT_nodes,:);
    Cons = [Cons, beta_wt(:) >= 5];
    Cons = [Cons, beta_wt(:) <= 45];

    Cons = [Cons, beta(setdiff(1:nb,WT_nodes),:) == zeros(nb-length(WT_nodes),T)];

    Cons = [Cons, P_wt(1,:).' >= 0];
    Cons = [Cons, P_wt(1,:).' <= WT1_av_kW(:) .* ((45 - beta(1,:).') / 40)];

    Cons = [Cons, P_wt(15,:).' >= 0];
    Cons = [Cons, P_wt(15,:).' <= WT2_av_kW(:) .* ((45 - beta(15,:).') / 40)];

    Cons = [Cons, P_wt(setdiff(1:nb,WT_nodes),:) == zeros(nb-length(WT_nodes),T)];

    %% ---------- 9.4 光伏约束 ----------
    Cons = [Cons, P_pv(21,:).' >= 0];
    Cons = [Cons, P_pv(21,:).' <= PV1_av_kW(:)];

    Cons = [Cons, P_pv(26,:).' >= 0];
    Cons = [Cons, P_pv(26,:).' <= PV2_av_kW(:)];

    Cons = [Cons, P_pv(setdiff(1:nb,PV_nodes),:) == zeros(nb-length(PV_nodes),T)];

    %% ---------- 9.5 柴发约束 ----------
    Pdg_used = P_dg(DG_nodes,:);

    Cons = [Cons, Pdg_used(:) >= DG_Pmin_kW];
    Cons = [Cons, Pdg_used(:) <= DG_Pmax_kW];

    Cons = [Cons, P_dg(setdiff(1:nb,DG_nodes),:) == zeros(nb-length(DG_nodes),T)];

    Qdg_used = Q_dg(DG_nodes,:);

    Cons = [Cons, Qdg_used(:) >= -1000];
    Cons = [Cons, Qdg_used(:) <=  1000];

    Cons = [Cons, Q_dg(setdiff(1:nb,DG_nodes),:) == zeros(nb-length(DG_nodes),T)];

    %% ---------- 9.6 储能约束 ----------
    Cons = [Cons, P_ch(setdiff(1:nb,BESS_nodes),:) == zeros(nb-length(BESS_nodes),T)];
    Cons = [Cons, P_dis(setdiff(1:nb,BESS_nodes),:) == zeros(nb-length(BESS_nodes),T)];
    Cons = [Cons, E_bess(setdiff(1:nb,BESS_nodes),:) == zeros(nb-length(BESS_nodes),T+1)];
    Cons = [Cons, u_ch(setdiff(1:nb,BESS_nodes),:) == zeros(nb-length(BESS_nodes),T)];
    Cons = [Cons, u_dis(setdiff(1:nb,BESS_nodes),:) == zeros(nb-length(BESS_nodes),T)];

    for jj = 1:length(BESS_nodes)
        n = BESS_nodes(jj);

        Cons = [Cons, P_ch(n,:).' >= 0];
        Cons = [Cons, P_ch(n,:).' <= BESS_Pch_max_kW * u_ch(n,:).'];

        Cons = [Cons, P_dis(n,:).' >= 0];
        Cons = [Cons, P_dis(n,:).' <= BESS_Pdis_max_kW * u_dis(n,:).'];

        Cons = [Cons, u_ch(n,:).' + u_dis(n,:).' <= 1];

        Cons = [Cons, E_bess(n,:).' >= BESS_Emin_kWh];
        Cons = [Cons, E_bess(n,:).' <= BESS_Emax_kWh];
    end

    Cons = [Cons, E_bess(9,1)  == E_now(9)];
    Cons = [Cons, E_bess(28,1) == E_now(28)];

    for t = 1:T
        Cons = [Cons, E_bess(BESS_nodes,t+1) == ...
            E_bess(BESS_nodes,t) ...
            + eta_ch * P_ch(BESS_nodes,t) * dt_h ...
            - (1/eta_dis) * P_dis(BESS_nodes,t) * dt_h];
    end

    %% ---------- 9.7 氢系统约束 ----------
    Cons = [Cons, Pel(setdiff(1:nb,H_nodes),:) == zeros(nb-length(H_nodes),T)];
    Cons = [Cons, Pfc(setdiff(1:nb,H_nodes),:) == zeros(nb-length(H_nodes),T)];
    Cons = [Cons, H(setdiff(1:nb,H_nodes),:) == zeros(nb-length(H_nodes),T+1)];
    Cons = [Cons, u_el(setdiff(1:nb,H_nodes),:) == zeros(nb-length(H_nodes),T)];
    Cons = [Cons, u_fc(setdiff(1:nb,H_nodes),:) == zeros(nb-length(H_nodes),T)];

    for jj = 1:length(H_nodes)
        n = H_nodes(jj);

        Cons = [Cons, Pel(n,:).' >= 0];
        Cons = [Cons, Pel(n,:).' <= Pel_max_kW * u_el(n,:).'];

        Cons = [Cons, Pfc(n,:).' >= 0];
        Cons = [Cons, Pfc(n,:).' <= Pfc_max_kW * u_fc(n,:).'];

        Cons = [Cons, u_el(n,:).' + u_fc(n,:).' <= 1];

        Cons = [Cons, H(n,:).' >= Hmin_kWh];
        Cons = [Cons, H(n,:).' <= Hmax_kWh];
    end

    Cons = [Cons, H(15,1) == H_now(15)];
    Cons = [Cons, H(22,1) == H_now(22)];

    for t = 1:T
        Cons = [Cons, H(H_nodes,t+1) == ...
            H(H_nodes,t) ...
            + eta_el * Pel(H_nodes,t) * dt_h ...
            - (1/eta_fc) * Pfc(H_nodes,t) * dt_h];
    end

    %% ---------- 9.8 电锅炉约束 ----------
    Cons = [Cons, P_EB(setdiff(1:nb,EB_nodes),:) == zeros(nb-length(EB_nodes),T)];

    Cons = [Cons, P_EB(EB_nodes,:).' >= 0];
    Cons = [Cons, P_EB(EB_nodes,:).' <= EB_Pmax_kW];

    %% ---------- 9.9 室温约束 ----------
    Cons = [Cons, Tin(1) == Tin_now];

    for t = 1:T
        Q_EB_kWth = eta_EB * P_EB(19,t);
        Q_DG_kWth = gamma_DG_heat * sum(P_dg(:,t));
        Q_heat_kWth = Q_EB_kWth + Q_DG_kWth;

        Cons = [Cons, Tin(t+1) == ...
            a_T * Tin(t) + (1-a_T) * Tout_C(t) + b_T * Q_heat_kWth];

        Cons = [Cons, Tin(t) >= Tmin_C];
        Cons = [Cons, Tin(t) <= Tmax_C_room];
    end

    Cons = [Cons, Tin(T+1) >= Tmin_C];
    Cons = [Cons, Tin(T+1) <= Tmax_C_room];

    %% ---------- 9.10 功率平衡 ----------
    Cons = [Cons, P_n == -upstream * P_ab + dnstream * P_ab];
    Cons = [Cons, Q_n == -upstream * Q_ab + dnstream * Q_ab];

    Cons = [Cons, ...
        P_n ...
        + Pd_serv ...
        + P_EB ...
        - P_dg ...
        - P_pv ...
        - P_wt ...
        - P_dis ...
        + P_ch ...
        - Pfc ...
        + Pel == zeros(nb,T)];

    Cons = [Cons, Q_n + 0.484 * Pd_serv - Q_dg == zeros(nb,T)];

    %% ================== 10) 目标函数 ==================
    Shed_kW = Pd_kW - Pd_serv;

    Obj_shed = dt_h * sum(sum(W_shed_mat .* Shed_kW));

    Obj_dg   = 0.01* dt_h * sum(P_dg(:));
    Obj_bess = 0.1 * dt_h * sum(P_ch(:) + P_dis(:));
    Obj_h2   = 0.2 * dt_h * sum(Pfc(:) + Pel(:));
    Obj_eb   = 0.02 * dt_h * sum(P_EB(:));

    Objective = Obj_shed + Obj_dg + Obj_bess + Obj_h2 + Obj_eb;

    %% ================== 11) 求解 ==================
    sol = optimize(Cons, Objective, opt);

    if sol.problem ~= 0
        fail_info = sol.info;
        fail_k = k;
        fprintf('滚动时刻 k = %d h 求解失败：%s\n', k, sol.info);

        if ~isempty(lastWin)
            fprintf('最后一次求解成功为 k = %d h，对应未来 24 h 调度范围为 %d-%d h。\n', ...
                lastWin.k, lastWin.t(1), lastWin.t(end));
        end

        break;
    end

    %% ================== 12) 只执行第 1 h 结果 ==================
    Pd_serv_v = value(Pd_serv);
    Shed_v = max(Pd_kW - Pd_serv_v, 0);

    P_wt_v  = value(P_wt);
    P_pv_v  = value(P_pv);
    P_dg_v  = value(P_dg);

    P_ch_v   = value(P_ch);
    P_dis_v  = value(P_dis);
    E_bess_v = value(E_bess);

    Pel_v = value(Pel);
    Pfc_v = value(Pfc);
    H_v   = value(H);

    P_EB_v = value(P_EB);
    Tin_v  = value(Tin);

    %% ---------- 保存最后一次求解成功的未来 24 h 数据 ----------
    % 若下一轮求解失败，例如 k = 74 h 失败，则这里保存的是 k = 73 h 的未来 24 h 结果
    lastWin = struct();

    lastWin.k = k;
    lastWin.t = (k : k + T - 1).';              % 未来 24 h 调度时段
    lastWin.t_state = ((k - 1) : (k + T - 1)).'; % 状态量有 T+1 个点

    % 每小时实际供电负荷构成
    lastWin.Serv_critical = sum(Pd_serv_v(CriticalBus_rec,:), 1).' * dt_h;
    lastWin.Serv_rel      = sum(Pd_serv_v(RelBus_rec,:), 1).' * dt_h;
    lastWin.Serv_non      = sum(Pd_serv_v(NonCriticalBus_rec,:), 1).' * dt_h;
    lastWin.Serv_total    = sum(Pd_serv_v, 1).' * dt_h;

    % 电储容量变化
    lastWin.E9  = E_bess_v(9,:).';
    lastWin.E28 = E_bess_v(28,:).';

    % 氢储容量变化
    lastWin.H15 = H_v(15,:).';
    lastWin.H22 = H_v(22,:).';

    %% ---------- 12.1 当前执行小时的分级负荷 ----------
    load_critical_1h = sum(Pd_kW(CriticalBus_rec,1)) * dt_h;
    load_rel_1h      = sum(Pd_kW(RelBus_rec,1)) * dt_h;
    load_non_1h      = sum(Pd_kW(NonCriticalBus_rec,1)) * dt_h;

    serv_critical_1h = sum(Pd_serv_v(CriticalBus_rec,1)) * dt_h;
    serv_rel_1h      = sum(Pd_serv_v(RelBus_rec,1)) * dt_h;
    serv_non_1h      = sum(Pd_serv_v(NonCriticalBus_rec,1)) * dt_h;

    shed_critical_1h = sum(Shed_v(CriticalBus_rec,1)) * dt_h;
    shed_rel_1h      = sum(Shed_v(RelBus_rec,1)) * dt_h;
    shed_non_1h      = sum(Shed_v(NonCriticalBus_rec,1)) * dt_h;
    shed_total_1h    = sum(Shed_v(:,1)) * dt_h;

    load_total_1h = sum(Pd_kW(:,1)) * dt_h;
    served_total_1h = sum(Pd_serv_v(:,1)) * dt_h;

    %% ---------- 12.2 结果记录 ----------
    rec_Load_critical(k) = load_critical_1h;
    rec_Load_rel(k)      = load_rel_1h;
    rec_Load_non(k)      = load_non_1h;

    rec_Serv_critical(k) = serv_critical_1h;
    rec_Serv_rel(k)      = serv_rel_1h;
    rec_Serv_non(k)      = serv_non_1h;

    rec_Serv_rate_critical(k) = 100 * serv_critical_1h / max(load_critical_1h,1e-9);
    rec_Serv_rate_rel(k)      = 100 * serv_rel_1h      / max(load_rel_1h,1e-9);
    rec_Serv_rate_non(k)      = 100 * serv_non_1h      / max(load_non_1h,1e-9);

    rec_Pd_total(k)    = load_total_1h;
    rec_Pserv_total(k) = served_total_1h;
    rec_Shed_total(k)  = shed_total_1h;

    rec_Shed_critical(k) = shed_critical_1h;
    rec_Shed_rel(k)      = shed_rel_1h;
    rec_Shed_non(k)      = shed_non_1h;

    rec_P_wt(k)  = sum(P_wt_v(:,1));
    rec_P_pv(k)  = sum(P_pv_v(:,1));
    rec_P_dg(k)  = sum(P_dg_v(:,1));
    rec_P_fc(k)  = sum(Pfc_v(:,1));
    rec_P_dis(k) = sum(P_dis_v(:,1));
    rec_P_ch(k)  = sum(P_ch_v(:,1));
    rec_P_el(k)  = sum(Pel_v(:,1));
    rec_P_EB(k)  = sum(P_EB_v(:,1));

    %% ---------- 12.3 生存判据 ----------
    if shed_critical_1h > tol_shed
        fprintf(['k = %d h 当前执行小时核心负荷开始失供：%.6f kWh，' ...
                 '滚动优化停止。\n'], k, shed_critical_1h);
        break;
    end

    survival_time_h = k * dt_h;

    fprintf(['k = %d h 执行完成：核心供电 = %.4f kWh，' ...
             '非核心切除 = %.4f kWh，E9 = %.2f，E28 = %.2f，' ...
             'H15 = %.2f，H22 = %.2f，Tin = %.2f\n'], ...
             k, serv_critical_1h, shed_rel_1h + shed_non_1h, ...
             E_bess_v(9,2), E_bess_v(28,2), H_v(15,2), H_v(22,2), Tin_v(2));

    %% ---------- 12.4 更新下一轮初始状态 ----------
    E_now(9)  = E_bess_v(9,2);
    E_now(28) = E_bess_v(28,2);

    H_now(15) = H_v(15,2);
    H_now(22) = H_v(22,2);

    Tin_now = Tin_v(2);

    rec_E9(k+1)  = E_now(9);
    rec_E28(k+1) = E_now(28);

    rec_H15(k+1) = H_now(15);
    rec_H22(k+1) = H_now(22);

    rec_Tin(k+1) = Tin_now;

end

%% ================== 13) 输出滚动优化结果 ==================
Tend = round(survival_time_h / dt_h);

fprintf('\n====================================\n');
fprintf('滚动优化下只供核心负荷最大生存时间 = %.2f h\n', survival_time_h);
fprintf('每次优化窗口 = %d h，执行步长 = %.1f h\n', Np, dt_h);
fprintf('生存判据：核心负荷硬约束全供；若优化不可行则停止。\n');

if survival_time_h >= Nsim * dt_h
    fprintf('注意：在 Nsim = %d h 范围内均可行，实际生存时间可能更长。\n', Nsim);
end

if ~isempty(fail_info)
    fprintf('首次失败信息：%s\n', fail_info);
end

fprintf('====================================\n');

if Tend > 0

    %% ---------- 13.1 累计统计 ----------
    total_load_kWh  = sum(rec_Pd_total(1:Tend));
    total_serv_kWh  = sum(rec_Pserv_total(1:Tend));
    total_shed_kWh  = sum(rec_Shed_total(1:Tend));

    critical_load_kWh = sum(rec_Load_critical(1:Tend));
    rel_load_kWh      = sum(rec_Load_rel(1:Tend));
    non_load_kWh      = sum(rec_Load_non(1:Tend));

    critical_serv_kWh = sum(rec_Serv_critical(1:Tend));
    rel_serv_kWh      = sum(rec_Serv_rel(1:Tend));
    non_serv_kWh      = sum(rec_Serv_non(1:Tend));

    critical_shed_kWh = sum(rec_Shed_critical(1:Tend));
    rel_shed_kWh      = sum(rec_Shed_rel(1:Tend));
    non_shed_kWh      = sum(rec_Shed_non(1:Tend));

    fprintf('\n========== 滚动优化累计统计 ==========\n');
    fprintf('累计总负荷需求 = %.4f kWh\n', total_load_kWh);
    fprintf('累计总供电量   = %.4f kWh\n', total_serv_kWh);
    fprintf('累计总失负荷   = %.4f kWh\n', total_shed_kWh);
    fprintf('累计总供电率   = %.2f %%\n', 100 * total_serv_kWh / total_load_kWh);

    fprintf('\n核心负荷需求 = %.4f kWh，供电 = %.4f kWh，失负荷 = %.6f kWh，供电率 = %.2f %%\n', ...
        critical_load_kWh, critical_serv_kWh, critical_shed_kWh, ...
        100 * critical_serv_kWh / critical_load_kWh);

    fprintf('相对关键负荷需求 = %.4f kWh，供电 = %.4f kWh，失负荷 = %.6f kWh，供电率 = %.2f %%\n', ...
        rel_load_kWh, rel_serv_kWh, rel_shed_kWh, ...
        100 * rel_serv_kWh / rel_load_kWh);

    fprintf('非关键负荷需求 = %.4f kWh，供电 = %.4f kWh，失负荷 = %.6f kWh，供电率 = %.2f %%\n', ...
        non_load_kWh, non_serv_kWh, non_shed_kWh, ...
        100 * non_serv_kWh / non_load_kWh);

    fprintf('\n末端状态：\n');
    fprintf('E9_end  = %.4f kWh\n', rec_E9(Tend+1));
    fprintf('E28_end = %.4f kWh\n', rec_E28(Tend+1));
    fprintf('H15_end = %.4f kWh\n', rec_H15(Tend+1));
    fprintf('H22_end = %.4f kWh\n', rec_H22(Tend+1));
    fprintf('Tin_end = %.4f degC\n', rec_Tin(Tend+1));

    fprintf('=====================================\n');

    %% ================== 14) 输出 Excel 数据 ==================
    xlsxFile = 'rolling_survival_core_results_with_last24h.xlsx';

    if exist(xlsxFile, 'file')
        delete(xlsxFile);
    end

    if ~isempty(lastWin)
        last_success_k = lastWin.k;
        last24_start_h = lastWin.t(1);
        last24_end_h   = lastWin.t(end);
    else
        last_success_k = NaN;
        last24_start_h = NaN;
        last24_end_h   = NaN;
    end

    Info_table = table( ...
        {'Nsim_h'; 'Np_h'; 'dt_h'; 'Tend_h'; 'fail_k_h'; 'fail_info'; ...
         'last_success_k_h'; 'last24_start_h'; 'last24_end_h'}, ...
        {num2str(Nsim); num2str(Np); num2str(dt_h); num2str(Tend); ...
         num2str(fail_k); fail_info; num2str(last_success_k); ...
         num2str(last24_start_h); num2str(last24_end_h)}, ...
        'VariableNames', {'Item','Value'});

    writetable(Info_table, xlsxFile, 'Sheet', 'Info');

    %% ---------- 14.1 已执行时段：每小时实际供电负荷构成 ----------
    tt = 1:Tend;

    Executed_served_load_table = table( ...
        tt(:), ...
        rec_Serv_critical(1:Tend).', ...
        rec_Serv_rel(1:Tend).', ...
        rec_Serv_non(1:Tend).', ...
        rec_Pserv_total(1:Tend).', ...
        'VariableNames', { ...
        'Time_h', ...
        'Critical_load_served_kWh', ...
        'Semi_critical_load_served_kWh', ...
        'Non_critical_load_served_kWh', ...
        'Total_served_kWh'});

    writetable(Executed_served_load_table, xlsxFile, 'Sheet', 'Executed_served_load');

    %% ---------- 14.2 已执行时段：电储容量变化 ----------
    Executed_BESS_table = table( ...
        (0:Tend).', ...
        rec_E9(1:Tend+1).', ...
        rec_E28(1:Tend+1).', ...
        'VariableNames', { ...
        'Time_h', ...
        'BESS_bus9_kWh', ...
        'BESS_bus28_kWh'});

    writetable(Executed_BESS_table, xlsxFile, 'Sheet', 'Executed_BESS');

    %% ---------- 14.3 已执行时段：氢储容量变化 ----------
    Executed_H2_table = table( ...
        (0:Tend).', ...
        rec_H15(1:Tend+1).', ...
        rec_H22(1:Tend+1).', ...
        'VariableNames', { ...
        'Time_h', ...
        'H2_bus15_kWh', ...
        'H2_bus22_kWh'});

    writetable(Executed_H2_table, xlsxFile, 'Sheet', 'Executed_H2');

    %% ---------- 14.4 最后一次求解成功：未来 24 h 供电负荷构成 ----------
    if ~isempty(lastWin)

        Last24_served_load_table = table( ...
            lastWin.t, ...
            lastWin.Serv_critical, ...
            lastWin.Serv_rel, ...
            lastWin.Serv_non, ...
            lastWin.Serv_total, ...
            'VariableNames', { ...
            'Time_h', ...
            'Critical_load_served_kWh', ...
            'Semi_critical_load_served_kWh', ...
            'Non_critical_load_served_kWh', ...
            'Total_served_kWh'});

        writetable(Last24_served_load_table, xlsxFile, 'Sheet', 'Last24_served_load');

        %% ---------- 14.5 最后一次求解成功：未来 24 h 电储容量变化 ----------
        Last24_BESS_table = table( ...
            lastWin.t_state, ...
            lastWin.E9, ...
            lastWin.E28, ...
            'VariableNames', { ...
            'Time_h', ...
            'BESS_bus9_kWh', ...
            'BESS_bus28_kWh'});

        writetable(Last24_BESS_table, xlsxFile, 'Sheet', 'Last24_BESS');

        %% ---------- 14.6 最后一次求解成功：未来 24 h 氢储容量变化 ----------
        Last24_H2_table = table( ...
            lastWin.t_state, ...
            lastWin.H15, ...
            lastWin.H22, ...
            'VariableNames', { ...
            'Time_h', ...
            'H2_bus15_kWh', ...
            'H2_bus22_kWh'});

        writetable(Last24_H2_table, xlsxFile, 'Sheet', 'Last24_H2');

    end

    fprintf('\nExcel 数据已输出：%s\n', xlsxFile);
    fprintf('其中 Last24_* sheet 为最后一次求解成功对应的未来 24 h 数据。\n');

end