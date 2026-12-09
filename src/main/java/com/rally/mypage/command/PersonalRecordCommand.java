package com.rally.mypage.command;

import com.rally.mypage.dao.PersonalRecordDao;
import com.rally.mypage.dto.PersonalRecordDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class PersonalRecordCommand {
    private final PersonalRecordDao dao;

    public PersonalRecordCommand(PersonalRecordDao dao) {
        this.dao = dao;
    }

    public List<PersonalRecordDto> list() {
        return dao.findAll();
    }
}
